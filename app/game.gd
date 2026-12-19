## Application composition root. Owns the exchange, the story runner, the
## simulation clock and the save slot. UI code only calls these actions and
## listens to signals; it never mutates the account or market directly.
extends Node

signal state_changed(reason: String)
signal tick
signal day_closed(day: int)
signal trade_filled(trade: Dictionary)
signal quant_bot_filled(event: Dictionary)
signal floor_event_reacted(event: Dictionary)
var floor_skits_seen: Array = []
var _floor_session := ""
signal order_rejected(error_key: String)
signal story_changed
signal film_changed(id: String)
var selected_modifiers: Array[String] = []
var selected_origin := "career_switcher"
var film_id := ""
var _film_tag := ""
var preview_films := false
var _quests_dirty := false
signal institutional_trade_filled(trade: Dictionary)
signal trade_book_requested(ticker: String)
var active_trade_book := "personal":
	get:
		if sandbox_mode or daily_sprint_active or (active_trade_book == "fund" and not is_fund_active()) \
				or (active_trade_book == "mandate" and not is_mandate_active()):
			active_trade_book = "personal"
		return active_trade_book
	set(value):
		active_trade_book = value if value in ["fund","mandate"] else "personal"

signal toast_requested(message: String)
signal headline_requested(payload: Dictionary)
signal sound_requested(sound: String)
signal game_started
signal game_loaded
signal game_saved
signal fast_forward_started
signal fast_forward_progress(value: float)
signal fast_forward_finished
signal fast_forward_stopped(result: Dictionary)
signal academy_changed
signal layout_changed
signal theme_changed
signal achievement_unlocked(achievement_ids: Array)
signal institutional_honor(key: String)
signal margin_call_triggered
signal close_feedback(streak: int, realized: float, who: String)
signal career_promoted(rank: int)
signal fund_launched(payload: Dictionary)
signal season_award_earned(record: Dictionary)
signal gap_advanced(stage: int, exceeded: bool)
signal challenge_finished(status: String, challenge_id: String)
signal price_alert_triggered(count: int)

const SAVE_VERSION := 1
const DEFAULT_SEED := "academy-2026"
const START_CASH := 100000.0
const CAREER_PRESETS := SmaPresets.CAREER_PRESETS
const SPEEDS := [1, 5, 10, 30, 60]
const AUTOSAVE_SECONDS := 20.0
const MAX_STEPS_PER_FRAME := 240
const MAX_CLOCK_FRAME_SECONDS := 0.5
const INTRO_TICKER := "APLA"
const INTRO_CASH_TARGET := 40.0
const FIRST_MANDATE_DAY := 4 # Day 05 in the trading room.
const FIRST_MANDATE_CAPITAL := 50000.0
const FIRST_MANDATE_DRAWDOWN := 8.0
const DAILY_RECORDS_PATH := "user://saves/daily_records.json"
const LEGACY_PATH := "user://saves/legacy.json"

var exchange: SmaExchange = null
var narrative: SmaStoryService = null
var academy: Dictionary = {}
var history: SmaHistoryService = null
var challenges: Dictionary = SmaChallenges.create_state()
var career: Dictionary = SmaCareer.create_state()
var wallet: Dictionary = SmaWallet.create_state()
var quant: Dictionary = SmaQuant.default_config()
var fund: Dictionary = SmaFund.create_state()
var mandate: Dictionary = SmaMandate.create_state()
var opening_mandate_record: Dictionary = {}
var alerts: Dictionary = SmaAlerts.create_state()
var office: Dictionary = SmaOffice.create_state()
var last_close_recap: Dictionary = {}
var last_headline: Dictionary = {}
var _pending_headline: Dictionary = {}
var celebrate_day := -1
var _office_drill_day := -1
var scenario_drill_active := false
var _pending_recap: Dictionary = {}
var _last_interactive_spawn_day := -1
var daily_sprint_active := false
var daily_sprint_code := ""
var shared_daily_code := ""
var daily_records: Array = []
var daily_records_path := DAILY_RECORDS_PATH
var legacy: Dictionary = SmaEndgame.create_legacy()
var legacy_path := LEGACY_PATH
var intro: Dictionary = {}
var opening_gap: Dictionary = {}
var opening_gap_active := false
var black_friday: Dictionary = {}
var black_friday_active := false
var started := false
var paused := true
var speed := 1
var selected_ticker := "APLA"
var chart_drawings: Dictionary = {}
var settings := {"locale": "zh_CN", "speed": 1, "layout": "beginner", "navMode": "guided",
	"theme": "pixel", "pixelMigrated": true, "showPixelOffice": true, "pixelOfficeMode": "auto", "reducedMotion": false, "autoCloseRecap": true,
	"chartPixelStepped": true, "fontScale": "comfortable",
	"colorScheme": "intl", "playerName": "", "displayMode": "windowed",
	"windowPreset": "auto", "uiScale": "auto",
	"masterVolume": 0.8, "musicVolume": 0.22, "sfxVolume": 0.75, "ambientVolume": 0.35, "muted": false,
	"ffStopDailyMovePct": SmaFastForward.DEFAULT_MOVE_PCT}
var sandbox_mode := false
var sandbox_config := {"cash": 100000.0, "seed": "sandbox-2026",
	"difficulty": "normal", "commission": 1.0}
var last_error := ""
var active_slot := 1
var save_path := SmaSaveService.SAVE_PATH
var _keep_save_backup := false
var settings_path := SmaSaveService.SETTINGS_PATH
var _saved_preferences: Dictionary = {}
var _keep_preferences_backup := false

const GLOBAL_PREFERENCES := ["locale", "theme", "colorScheme", "fontScale",
	"displayMode", "windowPreset", "uiScale", "masterVolume", "musicVolume",
	"sfxVolume", "ambientVolume", "muted", "autoCloseRecap", "reducedMotion", "showPixelOffice", "pixelOfficeMode", "layout"]

var _accum := 0.0
var _last_clock_frame_usec := Time.get_ticks_usec()
var _ui_accum := 0.0
var _autosave_accum := 0.0
var _last_day := 0
var _last_call_id := ""
var _story_pause := false
var _fast_forward_remaining := 0
var _fast_forward_total := 1
var last_stock_close_review: Dictionary = {}
var _fast_forward_active := false
var _jump: Dictionary = {}
var _settling_session := false


func _ready() -> void:
	academy_changed.connect(_sync_license_perks)
	academy_changed.connect(func(): _quests_dirty = true)
	state_changed.connect(func(reason):
		if reason in ["new_game","loaded"]:
			_quests_dirty = false
		elif reason in ["fund","mandate","career","option","multiasset","futures","journal","duel","bots","order","trade","challenge","bonds","quant"]:
			_quests_dirty = true)
	# The headless suites exercise game lifecycle without touching player preferences.
	if DisplayServer.get_name() == "headless":
		settings_path = ""
		legacy_path = ""
	_load_preferences()
	achievement_unlocked.connect(Platform.sync_achievements)
	academy = SmaAcademy.create_state()
	history = SmaHistoryService.new()
	shared_daily_code = SmaDailyChallenge.shared_date(SmaWebIo.query_param("daily"))
	var saved_daily := SmaSaveService.read(daily_records_path)
	daily_records = SmaDailyChallenge.normalize_records(saved_daily.get("records", []))
	load_legacy()


func load_legacy() -> void:
	if legacy_path.is_empty():
		legacy = SmaEndgame.create_legacy()
		return
	legacy = SmaEndgame.normalize_legacy(SmaSaveService.read(legacy_path))


func _save_legacy() -> bool:
	if legacy_path.is_empty():
		return true
	if not SmaSaveService.write(legacy, legacy_path):
		return false
	SmaWebIo.flush_idb()
	return true


func _load_preferences() -> void:
	_saved_preferences = SmaSaveService.read(settings_path) if not settings_path.is_empty() else {}
	_keep_preferences_backup = _saved_preferences.is_empty() and not settings_path.is_empty()
	if _keep_preferences_backup:
		_saved_preferences = SmaSaveService.read(settings_path + ".bak")
	var platform := get_node_or_null("/root/Platform")
	var preferred: String = platform.preferred_locale() if platform != null else ""
	settings["locale"] = preferred if not preferred.is_empty() else I18n.detect_default_locale(OS.get_locale())
	_apply_preference_values(_saved_preferences)
	var slot: Variant = _saved_preferences.get("activeSlot", 1)
	active_slot = clampi(int(slot), 1, SmaSaveService.SLOT_COUNT) if slot is float or slot is int else 1
	save_path = SmaSaveService.slot_path(active_slot)
	_apply_preferences()


func _apply_preference_values(values: Dictionary) -> void:
	for key: String in GLOBAL_PREFERENCES:
		if not values.has(key):
			continue
		var value: Variant = values[key]
		var expected := typeof(settings[key])
		if expected == TYPE_FLOAT and typeof(value) in [TYPE_INT, TYPE_FLOAT]:
			settings[key] = clampf(float(value), 0.0, 1.0)
		elif typeof(value) == expected:
			settings[key] = value
	if values.has("pixelOfficeMode") or values.get("showPixelOffice") is bool:
		var mode: Variant = values.get("pixelOfficeMode")
		if mode not in ["auto", "expanded", "hidden"]:
			mode = "auto" if bool(settings["showPixelOffice"]) else "hidden"
		settings["pixelOfficeMode"] = mode
		settings["showPixelOffice"] = mode != "hidden"


func _apply_preferences() -> void:
	I18n.set_locale(String(settings["locale"]))
	settings["locale"] = I18n.locale
	SmaUiTheme.set_theme_mode(String(settings["theme"]))
	SmaUiTheme.set_color_scheme(String(settings["colorScheme"]))
	SmaUiTheme.set_font_preset(String(settings["fontScale"]))
	_apply_layout(String(settings["layout"]))
	_apply_audio_settings()
	apply_display()


func save_preferences(keys: Array = []) -> bool:
	for key in keys:
		_saved_preferences[key] = settings[key]
	_saved_preferences["activeSlot"] = active_slot
	if settings_path.is_empty():
		return true
	if not SmaSaveService.write(_saved_preferences, settings_path, _keep_preferences_backup):
		return false
	_keep_preferences_backup = false
	SmaWebIo.flush_idb()
	return true


func save_before_exit() -> bool:
	var saved := true
	if started and not sandbox_mode:
		saved = save_game(false)
	var preferences_saved := save_preferences()
	if not (saved and preferences_saved):
		toast_requested.emit(I18n.t("toast.saveFailed"))
	return saved and preferences_saved


func return_to_title() -> bool:
	if not save_before_exit():
		return false
	started = false
	paused = true
	return true


func _process(_delta: float) -> void:
	# Godot can cap its frame delta on slow renderers. Use monotonic time so
	# 1× stays in sync, and cap gaps such as returning to a suspended tab.
	var now_usec := Time.get_ticks_usec()
	var elapsed := float(now_usec - _last_clock_frame_usec) / 1000000.0
	_last_clock_frame_usec = now_usec
	if is_cutscene_active():
		return
	if _quests_dirty and _milestone_career() and not _fast_forward_active:
		_quests_dirty = false
		var before:int = career.quests.claimedMainSteps.size()
		var pending:Dictionary = career.quests.sideQuests
		sync_quests()
		if before!=career.quests.claimedMainSteps.size() or pending!=career.quests.sideQuests:
			save_game(false)
			state_changed.emit("quests")
	offer_chapter()
	if is_cutscene_active():
		return
	_offer_milestone_story()
	_advance_live_clock(minf(elapsed, MAX_CLOCK_FRAME_SECONDS))


func _advance_live_clock(delta: float) -> void:
	if not started or exchange == null or opening_gap_active or black_friday_active or scenario_drill_active:
		return
	if _fast_forward_active:
		_process_fast_forward()
		return
	if is_cutscene_active() or paused or _story_pause or is_career_suspended():
		return
	_accum += delta * float(speed)
	_ui_accum += delta
	_autosave_accum += delta
	var steps := int(_accum)
	if steps <= 0:
		return
	_accum -= float(steps)
	_accum = minf(_accum, float(MAX_STEPS_PER_FRAME))
	_advance_steps(mini(steps, MAX_STEPS_PER_FRAME))
	if _ui_accum >= 0.08:
		_ui_accum = 0.0
		tick.emit()
	if _autosave_accum >= AUTOSAVE_SECONDS:
		_autosave_accum = 0.0
		save_game(false)


# ---------------------------------------------------------------------------
# Game lifecycle
# ---------------------------------------------------------------------------

func new_game_preset(id: String) -> void:
	var preset_id := id if CAREER_PRESETS.has(id) else "standard"
	var preset: Dictionary = CAREER_PRESETS[preset_id]
	new_game(String(preset["seed"]), float(preset["cash"]), true, preset_id)
	var ng_cycle := int(legacy.get("cycle", 0))
	career["ngCycle"] = ng_cycle
	if preset.has("walletStart"):
		var start_w := maxf(0.0, float(preset["walletStart"]))
		wallet["cash"] = SmaFormat.round_to(start_w, 2)
		wallet["lifetimeEarned"] = SmaFormat.round_to(start_w, 2)
	var ng_bonus := SmaEndgame.ng_plus_wallet_bonus(legacy)
	if ng_cycle > 0 and ng_bonus > 0.0:
		SmaWallet.credit(wallet, ng_bonus, "legacy_bonus", 0)
	save_game(false)
	state_changed.emit("new_game")


func new_game(seed_value: String = DEFAULT_SEED, initial_cash: float = START_CASH, prologue := false, preset_id := "standard", modifiers: Array = selected_modifiers) -> void:
	if not started and SmaSaveService.exists(save_path + ".bak"):
		_keep_save_backup = _decode_save(SmaSaveService.read(save_path)).is_empty()
	active_trade_book = "personal"
	sandbox_mode = false
	daily_sprint_active = false
	daily_sprint_code = ""
	_fast_forward_active = false
	_jump.clear()
	chart_drawings = {}
	var active := SmaChallengeModifiers.normalize_list(modifiers)
	selected_modifiers = []
	var rules := SmaPresets.apply_modifiers(SmaPresets.rules(preset_id), active)
	exchange = SmaExchange.new(seed_value, initial_cash,rules.feeBps,rules)
	exchange.state["openingPreview"] = true
	academy = SmaAcademy.create_state()
	history = SmaHistoryService.new()
	challenges = SmaChallenges.create_state()
	career = SmaCareer.create_state()
	career.presetId = preset_id if CAREER_PRESETS.has(preset_id) else "standard"
	career.activeModifiers = active
	film_id = ""
	if prologue:
		career.protagonist = SmaProtagonist.create_state(selected_origin)
	wallet = SmaWallet.create_state()
	quant = SmaQuant.default_config()
	fund = SmaFund.create_state()
	mandate = SmaMandate.create_state()
	opening_mandate_record = {}
	alerts = SmaAlerts.create_state()
	office = SmaOffice.create_state()
	_apply_run_rules()
	last_close_recap = {}
	last_headline = {}
	_pending_headline = {}
	celebrate_day = -1
	_office_drill_day = -1
	_pending_recap = {}
	_last_interactive_spawn_day = -1
	intro = {"plan": {}, "receipt": {}, "review": {}, "complete": false}
	opening_gap = {}
	opening_gap_active = false
	black_friday = {}
	black_friday_active = false
	scenario_drill_active = false
	narrative = SmaStoryService.new()
	narrative.setup(self)
	narrative.load_content()
	narrative.set_flag("operating_career", true)
	_connect_narrative()
	started = true
	paused = false
	speed = 1
	settings["speed"] = 1
	settings["locale"] = I18n.locale
	save_preferences(GLOBAL_PREFERENCES)
	settings["chartTimeframe"] = "1D"
	settings["navMode"] = "guided"
	selected_ticker = INTRO_TICKER
	_last_day = 0
	_last_call_id = ""
	_story_pause = false
	_accum = 0.0
	_ui_accum = 0.0
	_autosave_accum = 0.0
	game_started.emit()
	state_changed.emit("new_game")
	narrative.set_flag("originId", protagonist_origin())
	narrative.set_flag("presetId", current_preset_id())
	if prologue:
		play_cutscene("opening_prologue", "first_card")
	else:
		narrative.handle_event("game_new", {})
	save_game(false)


func _connect_narrative() -> void:
	if narrative == null:
		return
	narrative.story_started.connect(_on_story_started)
	narrative.story_finished.connect(_on_story_finished)
	narrative.view_changed.connect(_on_story_view_changed)
	narrative.milestone_decided.connect(func(): save_game(false))


func _on_story_started(_story_id: String) -> void:
	if not narrative.replay_mode:
		if _story_id=="black_friday":
			play_cutscene("black_friday_storm")
		elif _story_id in ["graduation","graduation_unfunded"] and 5 not in career.quests.announcedChapters:
			for n in range(1,6):
				if n not in career.quests.announcedChapters:
					career.quests.announcedChapters.append(n)
			play_cutscene("chapter_5")
		var stages := {"ch1_wang_enters":2,"ch3_protagonist_past":3,"ch4_aftermath_verdict":4}
		career.protagonist.noteStage = maxi(career.protagonist.noteStage,stages.get(_story_id,1))
	_story_pause = true
	story_changed.emit()
	state_changed.emit("story_started")


func _on_story_finished(story_id: String) -> void:
	_story_pause = narrative != null and narrative.is_active()
	story_changed.emit()
	state_changed.emit("story_finished")
	if narrative.finishing_replay:
		return
	if not sandbox_mode and not daily_sprint_active and SmaEndgame.restore_main_cgs(legacy, [story_id]):
		_save_legacy()
	if story_id == "epilogue" and not sandbox_mode and not daily_sprint_active:
		sync_quests()
		var eid:String = current_ending().id
		narrative.set_flag("ending_seal",eid)
		var film := "ending_"+("crisis_survivor" if eid=="steady_apprentice" else eid)
		if film not in career.protagonist.cutscenesSeen:
			career.protagonist.cutscenesSeen.append(film)
		if film not in legacy.unlockedCutscenes:
			legacy.unlockedCutscenes.append(film)
		if eid not in legacy.unlockedEndings:
			legacy.unlockedEndings.append(eid)
		SmaEndgame.award_era(legacy, current_preset_id())
		_save_legacy()
		play_cutscene(film,"credits")
		save_game(false)
	if not sandbox_mode and not daily_sprint_active:
		var bonds := SmaDeskBonds.ensure_state(career)
		if story_id == "rival_margin_call":
			SmaDeskBonds.add_affinity(bonds, "gu_yan", 6)
		var b_res := SmaDeskBonds.mark_story_completed(bonds, story_id)
		if bool(b_res.get("ok", false)) and bool(b_res.get("firstTime", false)):
			var bcid := String(b_res["charId"])
			var base_xp := 200 if bcid == "lin_lan" else 160
			var gained_xp := SmaOffice.scaled_xp(office, base_xp)
			academy["xp"] = int(academy.get("xp", 0)) + gained_xp
			var cash_map := {
				"gu_yan": 400.0, "chen_xi": 450.0, "lao_chen": 380.0,
				"su_he": 0.0, "lin_lan": 600.0,
			}
			var stipend := float(cash_map.get(bcid, 0.0))
			if stipend > 0.0:
				SmaWallet.credit(wallet, stipend, "bond_story", get_day())
			elif bcid == "su_he":
				if is_fund_active():
					for c in fund.get("clients", []):
						if typeof(c) == TYPE_DICTIONARY:
							c["trust"] = SmaFormat.round_to(clampf(float(c.get("trust", 65.0)) + 4.0, 0.0, 100.0), 1)
				elif is_mandate_active():
					mandate["trust"] = SmaFormat.round_to(clampf(float(mandate.get("trust", 80.0)) + 5.0, 0.0, 100.0), 1)
			_sync_office_financial_perks()
			if not _fast_forward_active:
				sound_requested.emit("bond_chime")
			toast_requested.emit(I18n.t("bond.storyCompleteToast", {
				"name": I18n.t("story.char.%s.name" % bcid),
				"gain": int(b_res["gain"]),
				"xp": gained_xp,
			}))
			save_game(false)
			academy_changed.emit()
			state_changed.emit("bonds")
	if (story_id in ["opening", "first_trade", "day_one", "rival_margin_call"] \
			or story_id in SmaStoryService.MILESTONE_ARCS) and not sandbox_mode:
		save_game.call_deferred(false)


func _on_story_view_changed() -> void:
	_unlock_current_cg()
	story_changed.emit()


func _unlock_current_cg() -> void:
	if sandbox_mode or daily_sprint_active or not narrative.is_active():
		return
	var path: String = narrative.current_node().get("cg","")
	if path.is_empty(): return
	var still := SmaProtagonist.main_still(narrative.active_id)
	if still != "" and path == SmaProtagonist.main_cg(still):
		if SmaEndgame.restore_main_cgs(legacy, [narrative.active_id]):
			_save_legacy()
		return
	var s2_still := SmaProtagonist.season2_still(narrative.active_id)
	if s2_still != "" and path == SmaProtagonist.season2_cg(s2_still):
		if SmaEndgame.restore_season2_cgs(legacy, [narrative.active_id]):
			_save_legacy()
		return
	for spec in SmaDeskBonds.CHARACTERS:
		if narrative.active_id == spec.storyId and path == SmaProtagonist.character_cg(spec.id) and spec.id not in legacy.unlockedCharacterCgs:
			legacy.unlockedCharacterCgs.append(spec.id)
			_save_legacy()
			return


func restart() -> void:
	new_game(DEFAULT_SEED)


# ---------------------------------------------------------------------------
# Simulation clock
# ---------------------------------------------------------------------------

func _advance_steps(steps: int, sample_quotes: bool = true) -> void:
	if exchange == null or steps <= 0:
		return
	var fills: Array = []
	var market_cues: Array[String] = []
	var call_before := _current_call_id()
	var track_intro_risk: bool = has_intro_task() and intro["review"].is_empty()
	for index in steps:
		var second := int(exchange.state["second"])
		if second == 0 and not _fast_forward_active and not is_jumping_to_event():
			market_cues.append("market_open_bell")
		var opens_next_session := second == SmaExchange.SESSION_SECONDS - 1
		if opens_next_session:
			if not is_jumping_to_event():
				market_cues.append("day_close")
			_record_intro_close()
			_capture_session_recap_pre_close()
			if has_opening_desk() and get_day() == SmaEarnings.OPENING_PREVIEW_DAY - 1:
				intro["openingPreviewShares"] = opening_preview_shares()
		exchange.advance_second(sample_quotes)
		if opens_next_session and not sandbox_mode:
			_apply_market_catalysts()
			if not daily_sprint_active:
				_advance_micro_events(get_day())
		if not fund.get("pendingOrders",[]).is_empty() or not mandate.get("pendingOrders",[]).is_empty():
			_process_institutional_orders()
		_check_price_alerts()
		if not exchange.last_player_fills.is_empty():
			_record_personal_mkt_hedges(exchange.last_player_fills)
			for fill in exchange.last_player_fills:
				_record_intro_fill(fill)
				_record_mindset_fill(fill)
				_mark_jump_event("orderFill", {"ticker": String(fill.get("ticker", ""))})
			fills.append_array(exchange.last_player_fills)
		if track_intro_risk:
			_sample_intro_open_loss()
		if not _jump.is_empty():
			var call := _current_call_id()
			if not call.is_empty() and call != call_before:
				_mark_jump_event("margin")
			if not _jump["events"].is_empty():
				break
	exchange.clear_player_fills()
	for cue in market_cues:
		sound_requested.emit(cue)
	var day_after := int(exchange.state["dayIndex"])
	var session_closed := day_after != _last_day
	_settling_session = session_closed
	if session_closed or not fills.is_empty():
		_reconcile_quant_bots()
	for fill in fills:
		_emit_trade_fill(fill)
	if session_closed:
		_last_day = day_after
		var early_assignments: Array = exchange.state.get("earlyAssignments", [])
		if not early_assignments.is_empty():
			toast_requested.emit(I18n.t("toast.optionAssignedEarly", {
				"count": early_assignments.size(),
				"ticker": String(early_assignments[0].get("ticker", ""))}))
			exchange.state["earlyAssignments"] = []
		var paid := 0.0
		var paid_count := 0
		var owed := 0.0
		var owed_count := 0
		for entry in exchange.state["account"].get("dividends", []):
			if int(entry.get("day", -1)) != day_after:
				continue
			var amount := float(entry.get("amount", 0.0))
			if amount >= 0.0:
				paid += amount
				paid_count += 1
			else:
				owed += -amount
				owed_count += 1
		var earnings_count := 0
		for item in exchange.news_today():
			if String(item.get("kind", "")) == "earnings":
				earnings_count += 1
		_begin_session_recap(day_after, paid)
		if paid_count > 0:
			_add_session_update("toast.dividendPaid", {"amount": SmaFormat.money(paid), "count": paid_count})
		if owed_count > 0:
			_add_session_update("toast.dividendOwed", {"amount": SmaFormat.money(owed), "count": owed_count})
		if earnings_count > 0:
			_add_session_update("toast.earningsToday", {"count": earnings_count})
		_record_rival_activity(day_after)
		run_quant_bots_step(-1, false)
		if not sandbox_mode and day_after in [2, 4, 6, 8, 12]:
			toast_requested.emit(I18n.t("toast.seatUpgrade.day%d" % day_after))
			academy_changed.emit()
		if has_opening_desk() and day_after == SmaEarnings.OPENING_PREVIEW_DAY:
			var preview_ev := opening_preview_result()
			if not preview_ev.is_empty():
				var pct_val := float(preview_ev.get("pct", 0.0))
				push_headline("headline.kicker.earnings", "headline.aplaPreview.title",
					"headline.aplaPreview.body", "bull" if pct_val >= 0.0 else "crisis",
					"APLA " + SmaFormat.pct(pct_val, 1), "dashboard", {
						"pct": SmaFormat.pct(pct_val, 1),
						"before": SmaFormat.money(float(preview_ev.get("priceBefore", 0.0))),
						"after": SmaFormat.money(float(preview_ev.get("priceAfter", 0.0))),
					})
		if has_opening_desk() and SmaMarketThemes.did_rotate(day_after):
			var wave := active_market_theme()
			if not wave.is_empty():
				push_headline("headline.kicker.wave", String(wave["headlineKey"]),
					String(wave["descKey"]), String(wave.get("tone", "wave")),
					I18n.t(String(wave["titleKey"])), "market")
		if has_opening_desk() and day_after == FIRST_MANDATE_DAY:
			toast_requested.emit(I18n.t("desk.inviteTitle"))
		_check_career_recovery(day_after)
		if narrative != null:
			# Preserve the settlement reason before opening the related story.
			if not _jump.get("events",{}).has("mandateComplete"):
				_bridge_stories()
			narrative.handle_event("day_closed", {"day": day_after})
		academy_sync_practice()
		_check_challenges()
		_advance_career()
		_advance_fund()
		if _milestone_career() and not narrative.flags.has(SmaStoryService.MACRO_ARC):
			var seed := String(exchange.state["seed"])
			var prior_regime := String(SmaMacro.snapshot(day_after - 1, seed,SmaPresets.modifier(exchange.state,"rateOffset"))["regime"])
			narrative.observe_macro_shift(day_after, prior_regime, SmaMacro.snapshot(day_after, seed,SmaPresets.modifier(exchange.state,"rateOffset")))
		_advance_mandate()
		_advance_studio(day_after)
		_advance_mindset_and_visitors(day_after)
		if not _jump.is_empty():
			_collect_jump_open_events(day_after)
		if daily_sprint_active and day_after >= SmaDailyChallenge.SPRINT_DAYS:
			_mark_jump_event("dailySprint")
			paused = true
			var sprint_res := record_daily_sprint()
			toast_requested.emit(I18n.t("daily.completedToast", {
				"code": daily_sprint_code,
				"grade": String(sprint_res.get("grade", "B")),
				"score": int(sprint_res.get("score", 1000)),
			}))
		sync_quests()
		_finalize_session_recap()
		state_changed.emit("recap")
	var call_after := _current_call_id()
	if call_after != call_before and not call_after.is_empty():
		toast_requested.emit(I18n.t("toast.margin_call"))
		margin_call_triggered.emit()
		_check_career_recovery(day_after)
		if narrative != null:
			narrative.handle_event("margin_call", {"id": call_after})
	if not fills.is_empty():
		state_changed.emit("trade")
		academy_sync_practice()
	if session_closed:
		_settling_session = false
		if _offer_milestone_story() or save_game(false):
			_autosave_accum = 0.0
		day_closed.emit(day_after)


func _emit_trade_fill(fill: Dictionary) -> void:
	if exchange!=null and not sandbox_mode:
		if exchange._find_order(str(fill.get("orderId",""))).get("type")=="limit":
			career.quests.facts.limitFill = true
		if fill.get("action")=="closeShort" and fill.get("realized",0)>0:
			career.quests.facts.shortWin = true
	if fill.get("action") in ["closeLong", "closeShort"] and exchange != null and not _fast_forward_active:
		var mindset: Dictionary = career.get("mindset", {}).duplicate()
		mindset["equity"] = get_equity()
		var review := SmaTradePostmortem.latest_closed_summary(exchange.state["account"],
			active_market_theme(), mindset, exchange.state.get("corporateActions", []))
		if not review.is_empty() and review.get("orderId") == fill.get("orderId"):
			review["exchangeId"] = exchange.get_instance_id()
			last_stock_close_review = review
	trade_filled.emit(fill)
	if narrative != null:
		narrative.handle_event("trade_filled", fill)
		if fill.get("side") == "short" or fill.get("action") == "openShort":
			narrative.handle_event("short_opened", fill)
	if String(fill.get("action", "")) == "closeLong" and float(fill.get("realized", 0.0)) > 0.0:
		_push_side_comment("note_tax", "story.char.su_he.name", "note.taxProfit")
	if SmaEtfs.is_etf(String(fill.get("ticker", ""))):
		_push_side_comment("note_etf", "story.char.lin_lan.name", "note.etfCore")


func has_intro_task() -> bool:
	return SmaIntroController.has_task(self)


func set_intro_plan(reason: String, exit_rule: String, max_loss: float) -> bool:
	return SmaIntroController.set_plan(self, reason, exit_rule, max_loss)


func finish_intro_review() -> void:
	SmaIntroController.finish_review(self)


func opening_gap_unlocked() -> bool:
	return SmaTrainingChapters.opening_gap_unlocked(self)


func enter_opening_gap() -> bool:
	return SmaTrainingChapters.enter_opening_gap(self)


func leave_opening_gap() -> void:
	SmaTrainingChapters.leave_opening_gap(self)


func apply_opening_gap(index: int, stage: int, event: String, value: String = "",
		outcome: String = "unrecorded") -> bool:
	return SmaTrainingChapters.apply_opening_gap(self, index, stage, event, value, outcome)


func black_friday_unlocked() -> bool:
	return SmaTrainingChapters.black_friday_unlocked(self)


func enter_black_friday() -> bool:
	if not SmaTrainingChapters.enter_black_friday(self):
		return false
	if not narrative.seen.has("black_friday") and not SmaBlackFriday.is_complete(black_friday):
		narrative.handle_event("story_ch3_storm_gathering")
		narrative.start_story("black_friday")
	return true


func leave_black_friday() -> void:
	SmaTrainingChapters.leave_black_friday(self)


func apply_black_friday(index: int, stage: int, event: String, value: String = "") -> bool:
	return SmaTrainingChapters.apply_black_friday(self, index, stage, event, value)


func set_intro_exit_outcome(value: String) -> void:
	SmaIntroController.set_exit_outcome(self, value)


func _record_intro_fill(fill: Dictionary) -> void:
	SmaIntroController.record_fill(self, fill)


func _sample_intro_open_loss() -> void:
	SmaIntroController.sample_open_loss(self)


func _capture_session_recap_pre_close() -> void:
	if exchange == null:
		return
	var account: Dictionary = exchange.state["account"]
	var companies: Dictionary = exchange.state["companies"]
	var closed_day := int(exchange.state["dayIndex"])
	var eq_end := exchange.equity()
	var eq_start := float(account.get("initialCash", START_CASH))
	var eq_hist: Array = account.get("equityHistory", [])
	for pt in eq_hist:
		if int(pt.get("day", -1)) < closed_day:
			eq_start = float(pt.get("equity", eq_start))
	var best_ticker := ""
	var best_pnl := -INF
	var worst_ticker := ""
	var worst_pnl := INF
	var has_book := false
	for tk in account.get("positions", {}).keys():
		var qty := int(account["positions"][tk].get("qty", 0))
		if qty <= 0 or not companies.has(tk):
			continue
		has_book = true
		var cs: Dictionary = companies[tk]
		var dpnl := (float(cs["last"]) - float(cs["prevClose"])) * float(qty)
		if dpnl > best_pnl:
			best_pnl = dpnl
			best_ticker = String(tk)
		if dpnl < worst_pnl:
			worst_pnl = dpnl
			worst_ticker = String(tk)
	for tk in account.get("shorts", {}).keys():
		var sqty := int(account["shorts"][tk].get("qty", 0))
		if sqty <= 0 or not companies.has(tk):
			continue
		has_book = true
		var cs: Dictionary = companies[tk]
		var spnl := (float(cs["prevClose"]) - float(cs["last"])) * float(sqty)
		if spnl > best_pnl:
			best_pnl = spnl
			best_ticker = "-%s" % String(tk)
		if spnl < worst_pnl:
			worst_pnl = spnl
			worst_ticker = "-%s" % String(tk)
	_pending_recap = {
		"closedDay": closed_day,
		"date": SmaCalendar.iso_date(closed_day),
		"equityStart": SmaFormat.round_to(eq_start, 2),
		"equityEnd": SmaFormat.round_to(eq_end, 2),
		"pnl": SmaFormat.round_to(eq_end - eq_start, 2),
		"pnlPct": SmaFormat.round_to((eq_end - eq_start) / maxf(1.0, eq_start) * 100.0, 2),
		"hasBook": has_book,
		"bestTicker": best_ticker if best_pnl > -INF * 0.5 else "",
		"bestPnl": SmaFormat.round_to(best_pnl, 2) if best_pnl > -INF * 0.5 else 0.0,
		"worstTicker": worst_ticker if worst_pnl < INF * 0.5 else "",
		"worstPnl": SmaFormat.round_to(worst_pnl, 2) if worst_pnl < INF * 0.5 else 0.0,
	}
	if not sandbox_mode and not daily_sprint_active:
		_pending_recap["walletBefore"] = float(wallet["cash"])
		if is_fund_active():
			var nav_history: Array = fund["history"]
			var previous: Dictionary = last_close_recap.get("fundSummary", {})
			var unit_before := float(previous.get("navPerUnit", 0.0))
			if fund.get("createdDay") == closed_day:
				unit_before = 1.0
			elif unit_before <= 0.0 and not nav_history.is_empty():
				unit_before = float(nav_history[-1]["navPerUnit"])
			_pending_recap["fundUnitBefore"] = unit_before


func _begin_session_recap(day_after: int, dividends_paid: float) -> void:
	if _pending_recap.is_empty():
		return
	var prev_rank := int(last_close_recap.get("rank", 0))
	var now_rank := 1
	for entry in rival_leaderboard():
		if bool(entry.get("isPlayer", false)):
			now_rank = int(entry.get("rank", 1))
			break
	var recap := _pending_recap.duplicate(true)
	recap.erase("walletBefore")
	recap.erase("fundUnitBefore")
	recap["nextDay"] = day_after
	recap["dividends"] = SmaFormat.round_to(dividends_paid, 2)
	recap["sessionUpdates"] = []
	recap["rank"] = now_rank
	recap["prevRank"] = prev_rank if prev_rank > 0 else now_rank
	# The settlement pass can already be on the next session. Attribute fills by
	# their own timestamps, including bots removed before the closing bell.
	var exits := []
	recap.botPnl = 0.0
	recap.botCount = quant_bots_summary().count
	recap.stopped = false
	for trade in exchange.state.account.trades:
		if trade.get("day",-1) != recap.closedDay:
			continue
		if trade.has("botId"):
			recap.botPnl += trade.get("realized", 0.0)
		if trade.get("stopTriggered", false):
			recap.stopped = true
		if trade.get("action","") in ["closeLong", "closeShort", "sell", "cover"]:
			exits.append({"ticker":trade.ticker, "pnl":trade.realized})
	if not exits.is_empty():
		exits.sort_custom(func(a,b): return a.pnl > b.pnl)
		recap.bestExit = exits.front()
		recap.worstExit = exits.back()
	last_close_recap = recap


func _finalize_session_recap() -> void:
	var before := _pending_recap
	_pending_recap = {}
	if not before.has("walletBefore"):
		return
	last_close_recap["walletDelta"] = SmaFormat.round_to(float(wallet["cash"]) - float(before["walletBefore"]), 2)
	var mindset := SmaMindset.ensure_state(career)
	var closed_day := int(before["closedDay"])
	last_close_recap["mindsetState"] = String(mindset["state"])
	last_close_recap["mindsetScore"] = roundi(float(mindset["composure"]))
	last_close_recap["disciplineDelta"] = SmaMindset.discipline_points(mindset, closed_day - 1, closed_day)
	var unit_before := float(before.get("fundUnitBefore", 0.0))
	if is_fund_active() and unit_before > 0.0:
		var quotes := fund_quotes()
		var metrics := SmaFund.metrics(fund, quotes, exchange.market_index(),
			float(quotes.get("MKT", {}).get("last", 0.0)), get_day())
		var strategy := SmaFund.strategy_status(fund, quotes, exchange.state, metrics, get_day())
		var unit_change := (float(metrics["navPerUnit"]) / unit_before - 1.0) * 100.0
		last_close_recap["fundSummary"] = {
			"navChangePct": SmaFormat.round_to(unit_change, 2),
			"navPerUnit": float(metrics["navPerUnit"]),
			"strategyStatus": String(strategy["status"]),
			"bearActive": bool(fund.get("bearStress", {}).get("active", false)),
		}


func _add_session_update(key: String, params: Dictionary) -> void:
	if _settling_session and last_close_recap.has("sessionUpdates"):
		last_close_recap["sessionUpdates"].append({"key": key, "params": params})
	else:
		toast_requested.emit(I18n.t(key, params))


func _record_intro_close() -> void:
	SmaIntroController.record_close(self)


func _record_rival_activity(day: int) -> void:
	if exchange == null or narrative == null or sandbox_mode or daily_sprint_active:
		return
	SmaRivals.mark_close(exchange.state)
	var start_cash := maxf(1.0, float(exchange.state["account"].get("initialCash", START_CASH)))
	var player_return := (get_equity() / start_cash - 1.0) * 100.0
	var gu := SmaRivals.gu_yan_snapshot(exchange.state, start_cash)
	var activity := SmaRivals.next_activity(gu, player_return, day, narrative.flags)
	if activity.is_empty():
		return
	narrative.set_flag(String(activity["flag"]), day)
	if activity["kind"] == "margin":
		narrative.set_flag("rival_margin_call", day)
		if not settings.get("reducedMotion",false): sound_requested.emit("rival_crash")
		SmaNews.publish_desk_update(exchange.state, "rivalMargin", float(gu["returnPct"]))
		SmaAcademy.record_milestone(academy, "rivalMarginWitness")
		toast_requested.emit(I18n.t("desk.intel.rivalMargin"))
		push_headline("headline.kicker.flash", "headline.rivalMargin.title",
			"headline.rivalMargin.body", "crisis",
			SmaFormat.pct(float(gu["returnPct"]), 1), "dashboard", {
				"ret": SmaFormat.pct(float(gu["returnPct"]), 1),
			})
		narrative.handle_event("rival_margin_called", {"day": day})
		_sync_achievements()
	else:
		SmaNews.publish_desk_update(exchange.state, "rivalLead", float(activity["leadPct"]))
	state_changed.emit("rival")


func has_opening_desk() -> bool:
	return not sandbox_mode and exchange != null and exchange.state.get("openingPreview", false)


func opening_preview_shares() -> int:
	var account: Dictionary = exchange.state["account"]
	var ticker := SmaEarnings.OPENING_PREVIEW_TICKER
	return int(account["positions"].get(ticker, {}).get("qty", 0)) \
		- int(account["shorts"].get(ticker, {}).get("qty", 0))


func opening_preview_result() -> Dictionary:
	for event: Dictionary in exchange.news_items():
		if event.get("template") == SmaEarnings.OPENING_PREVIEW_TEMPLATE:
			return event
	return {}


func opening_mandate_available() -> bool:
	return has_opening_desk() and get_day() >= FIRST_MANDATE_DAY and not is_fund_active() \
		and String(mandate.get("status", "none")) == "none" \
		and (narrative == null or not bool(narrative.seen.get("client_trust", false)))


func is_mandate_active() -> bool:
	return not sandbox_mode and exchange != null \
		and String(mandate.get("status", "none")) == "active"


func has_mandate_record() -> bool:
	return not sandbox_mode and exchange != null \
		and String(mandate.get("status", "none")) in ["active", "completed", "breached"]


func show_opening_mandate_card() -> bool:
	return not sandbox_mode and exchange != null and not is_fund_active() \
		and (opening_mandate_available() or has_mandate_record())


func mandate_metrics() -> Dictionary:
	if exchange == null:
		return {}
	return SmaMandate.metrics(mandate, fund_quotes(), get_day())


func mandate_positions() -> Array:
	if exchange == null:
		return []
	return SmaMandate.position_rows(mandate, fund_quotes())


func mandate_unlocked_tickers() -> Array[String]:
	var out: Array[String] = []
	if exchange == null:
		return out
	var active_cid := String(mandate.get("clientId", SmaMandate.CLIENT_ID)) if is_mandate_active() else ""
	var preferred := ["APLA", "MSFY", "NVDO", "GOGL", "BRKB", "JNJX", "VISO", "CSTK", "TSLO"]
	var companies: Dictionary = exchange.state.get("companies", {})
	for tk in preferred:
		if companies.has(tk) and not bool(companies[tk].get("delisted", false)) \
				and not bool(market_lock_info(tk).get("locked", false)):
			if active_cid != "" and not bool(SmaMandate.ticker_rule(active_cid, tk, companies[tk].get("company", {})).get("ok", true)):
				continue
			out.append(tk)
	var rest: Array[String] = []
	for raw_tk in companies.keys():
		var tk := String(raw_tk)
		if out.has(tk) or bool(companies[tk].get("delisted", false)):
			continue
		if not bool(market_lock_info(tk).get("locked", false)):
			if active_cid != "" and not bool(SmaMandate.ticker_rule(active_cid, tk, companies[tk].get("company", {})).get("ok", true)):
				continue
			rest.append(tk)
	rest.sort()
	out.append_array(rest)
	return out


func accept_opening_mandate() -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	if sandbox_mode or is_fund_active():
		return {"ok": false, "error": "mandate.errorUnavailable"}
	if String(mandate.get("clientId", SmaMandate.CLIENT_ID)) != SmaMandate.CLIENT_ID \
			and String(mandate.get("status", "none")) == "breached":
		return accept_client_mandate(String(mandate["clientId"]))
	var status := String(mandate.get("status", "none"))
	if status == "none" and not opening_mandate_available():
		return {"ok": false, "error": "mandate.errorUnavailable"}
	var res := SmaMandate.start(mandate, get_day(), _mandate_trust_bonus())
	if not bool(res.get("ok", false)):
		last_error = String(res.get("error", "mandate.errorUnavailable"))
		order_rejected.emit(last_error)
		return res
	toast_requested.emit(I18n.t("mandate.toastSigned", {
		"amount": SmaFormat.money(SmaMandate.CAPITAL),
		"days": SmaMandate.DURATION_DAYS,
	}))
	sound_requested.emit("mandate_sign")
	save_game(false)
	state_changed.emit("mandate")
	return res


func active_market_theme() -> Dictionary:
	if exchange == null:
		return {}
	return SmaMarketThemes.active(get_day(), String(exchange.state.get("seed", DEFAULT_SEED)))


func push_headline(kicker_key: String, title_key: String, body_key: String,
		tone: String = "milestone", badge: String = "", target: String = "",
		params: Dictionary = {}, sound_override: String = "") -> void:
	if exchange == null or sandbox_mode or daily_sprint_active:
		return
	var day := get_day()
	var payload := {
		"kickerKey": kicker_key, "titleKey": title_key, "bodyKey": body_key,
		"tone": tone, "badge": badge, "target": target, "params": params,
		"sound": sound_override,
		"day": day, "date": SmaCalendar.iso_date(day),
	}
	if tone in ["milestone", "bull"]:
		celebrate_day = day
	last_headline = payload
	if _fast_forward_active:
		if _pending_headline.is_empty() \
				or _headline_priority(tone) >= _headline_priority(String(_pending_headline.get("tone", "wave"))):
			_pending_headline = payload
		return
	headline_requested.emit(payload)


static func _headline_priority(tone: String) -> int:
	match tone:
		"crisis":
			return 3
		"milestone":
			return 2
		"bull":
			return 2
		_:
			return 1


func completed_mandate_clients() -> Array[String]:
	var done: Array[String] = []
	if opening_mandate_record is Dictionary and String(opening_mandate_record.get("status", "")) == "completed":
		var rec_id := String(opening_mandate_record.get("clientId", SmaMandate.CLIENT_ID))
		if not done.has(rec_id):
			done.append(rec_id)
	for raw_id in mandate.get("completedClients", []):
		var cid := String(raw_id)
		if not done.has(cid):
			done.append(cid)
	if String(mandate.get("status", "")) == "completed":
		var cur_id := String(mandate.get("clientId", SmaMandate.CLIENT_ID))
		if not done.has(cur_id):
			done.append(cur_id)
	return done


func available_client_mandates() -> Array[Dictionary]:
	if not has_opening_desk() or is_fund_active() or is_mandate_active():
		return []
	var rank := get_career_rank()
	if rank not in [2, 3, 4]:
		return []
	var done := completed_mandate_clients()
	if not done.has(SmaMandate.CLIENT_ID):
		return []
	return SmaMandate.roster_for_rank(rank, done)


func available_rare_tenders() -> Array[Dictionary]:
	if exchange == null or not has_opening_desk() or is_fund_active() or is_mandate_active():
		return []
	var rank := get_career_rank()
	if rank not in [2, 3, 4]:
		return []
	var done := completed_mandate_clients()
	if not done.has(SmaMandate.CLIENT_ID):
		return []
	return SmaMandate.active_tenders(get_day(),
		String(exchange.state.get("seed", DEFAULT_SEED)), rank, done)


func advanced_mandate_available() -> bool:
	for c: Dictionary in available_client_mandates():
		if String(c["id"]) == SmaMandate.ADVANCED_ID:
			return true
	return false


func accept_advanced_mandate() -> Dictionary:
	return accept_client_mandate(SmaMandate.ADVANCED_ID)


func accept_client_mandate(client_id: String) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	if sandbox_mode or is_fund_active() or is_career_suspended():
		return _reject_order("mandate.errorUnavailable")
	if client_id == SmaMandate.CLIENT_ID:
		return accept_opening_mandate()
	if not SmaMandate.client_ids().has(client_id):
		return _reject_order("mandate.errorUnavailable")
	var rank := get_career_rank()
	var contract := SmaMandate.terms(client_id)
	if rank not in [2, 3, 4] or rank < int(contract["minRank"]):
		return _reject_order("mandate.errorUnavailable")
	var done := completed_mandate_clients()
	var is_retry: bool = String(mandate.get("clientId", "")) == client_id \
		and String(mandate.get("status", "")) == "breached"
	var is_new := done.has(SmaMandate.CLIENT_ID) and not is_mandate_active() and not done.has(client_id)
	if is_new and SmaMandate.is_rare_tender(client_id):
		var tender_listed := false
		for t: Dictionary in available_rare_tenders():
			if String(t["id"]) == client_id:
				tender_listed = true
				break
		if not tender_listed:
			return _reject_order("mandate.errorUnavailable")
	if not (is_new or is_retry):
		return _reject_order("mandate.errorUnavailable")
	var was_wang_done := String(mandate.get("clientId", "")) == SmaMandate.CLIENT_ID \
		and String(mandate.get("status", "")) == "completed"
	var account := SmaMandate.create_state() if not is_retry else mandate
	account["completedClients"] = done.duplicate()
	var result := SmaMandate.start(account, get_day(), _mandate_trust_bonus(), client_id)
	if not result.get("ok", false):
		return _reject_order(String(result["error"]))
	if was_wang_done and opening_mandate_record.is_empty():
		opening_mandate_record = mandate
	mandate = account
	_apply_run_rules()
	var cdef := SmaMandate.client_def(client_id)
	toast_requested.emit(I18n.t("mandate.toastClientSigned", {
		"client": I18n.t(String(cdef["nameKey"])),
		"amount": SmaFormat.money(float(contract["capital"])),
		"days": int(contract["days"]),
	}))
	sound_requested.emit("mandate_sign")
	save_game(false)
	state_changed.emit("mandate")
	return result


func _mandate_trust_bonus() -> float:
	var base := 65.0 if mandate.get("status") == "breached" else float(SmaMandate.START_TRUST)
	return float(origin_traits().trustBonus)+float(office_perks()["clientTrustBonus"]) \
		+ (base * 0.15 if SmaAcademy.has_license(academy, "steward") else 0.0)


func mandate_buy(ticker: String, qty: int) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	if is_career_suspended():
		return _reject_order("wallet.reviewTradingBlocked")
	var symbol := ticker.to_upper()
	var company: Dictionary = exchange.state.get("companies", {}).get(symbol, {})
	if company.is_empty() or bool(company.get("delisted", false)):
		last_error = "error.unknownTicker"
		order_rejected.emit(last_error)
		return {"ok": false, "error": last_error}
	if exchange.is_trading_halted(symbol):
		return _reject_order("order.halted")
	if bool(market_lock_info(symbol).get("locked", false)):
		last_error = "mandate.errorLockedTicker"
		order_rejected.emit(last_error)
		return {"ok": false, "error": last_error}
	var res := SmaMandate.buy(mandate, fund_quotes(), symbol, qty, get_day(),
		float(office_perks()["executionImprovementPct"]), company.get("company", {}),
		SmaStaffSkills.operations_discount(fund, get_day()))
	if not bool(res.get("ok", false)):
		last_error = String(res.get("error", "mandate.errorNotActive"))
		order_rejected.emit(last_error)
		return res
	var fill: Dictionary = res["trade"]
	_institutional_fill("mandate",fill)
	toast_requested.emit(I18n.t("mandate.toastBought", {
		"ticker": symbol, "qty": int(fill["qty"]),
		"price": SmaFormat.money(float(fill["price"])),
	}))
	save_game(false)
	state_changed.emit("mandate")
	return res


func mandate_sell(ticker: String, qty: int) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	if is_career_suspended():
		return _reject_order("wallet.reviewTradingBlocked")
	var symbol := ticker.to_upper()
	var res := SmaMandate.sell(mandate, fund_quotes(), symbol, qty, get_day(),
		float(office_perks()["executionImprovementPct"]), SmaStaffSkills.operations_discount(fund, get_day()))
	if not bool(res.get("ok", false)):
		last_error = String(res.get("error", "mandate.errorNoPosition"))
		order_rejected.emit(last_error)
		return res
	var fill: Dictionary = res["trade"]
	_institutional_fill("mandate",fill)
	toast_requested.emit(I18n.t("mandate.toastSold", {
		"ticker": symbol, "qty": int(fill["qty"]),
		"price": SmaFormat.money(float(fill["price"])),
	}))
	save_game(false)
	state_changed.emit("mandate")
	return res


func _advance_mandate() -> void:
	if exchange == null or sandbox_mode or daily_sprint_active:
		return
	var res := SmaMandate.apply_close(mandate, fund_quotes(), get_day())
	if not bool(res.get("changed", false)):
		return
	var ev := String(res.get("event", ""))
	if ev == "completed":
		if mandate.get("maxDrawdownPct",0)<5:
			career.quests.facts.lowRiskDelivery = true
		_mark_jump_event("mandateComplete")
		if res.get("returnPct",0)>0: institutional_honor.emit("honor.client")
		if mandate.get("clientId") == SmaMandate.CLIENT_ID and mandate["attempts"] == 1:
			SmaAcademy.record_milestone(academy, "wangSafe")
			_sync_achievements()
		var payout := float(res.get("payout", 0.0))
		SmaWallet.credit(wallet, payout, "mandate", get_day())
		var gained_xp := SmaOffice.scaled_xp(office, int(res.get("xp", 0)))
		if gained_xp > 0:
			academy["xp"] = int(academy.get("xp", 0)) + gained_xp
			mandate["xpAwarded"] = gained_xp
			academy_changed.emit()
		toast_requested.emit(I18n.t("mandate.toastCompleted", {
			"ret": SmaFormat.pct(float(res.get("returnPct", 0.0)), 2),
			"payout": SmaFormat.money(payout),
			"xp": gained_xp,
		}))
		var cdef := SmaMandate.client_def(String(mandate.get("clientId", SmaMandate.CLIENT_ID)))
		push_headline("headline.kicker.mandate", "headline.mandateComplete.title",
			"headline.mandateComplete.body", "milestone",
			"+" + SmaFormat.money(payout), "fund", {
				"client": I18n.t(String(cdef["nameKey"])),
				"ret": SmaFormat.pct(float(res.get("returnPct", 0.0)), 2),
				"payout": SmaFormat.money(payout),
			}, "mandate_payout")
		var m_bonds := SmaDeskBonds.ensure_state(career)
		SmaDeskBonds.add_affinity(m_bonds, "lin_lan", 8)
		SmaDeskBonds.add_affinity(m_bonds, "su_he", 6)
		_sync_office_financial_perks()
	elif ev == "breached":
		_mark_jump_event("mandateBreach")
		toast_requested.emit(I18n.t("mandate.toastBreached", {
			"drawdown": SmaFormat.pct_plain(float(res.get("maxDrawdownPct", 0.0)), 2),
		}))
		var bdef := SmaMandate.client_def(String(mandate.get("clientId", SmaMandate.CLIENT_ID)))
		push_headline("headline.kicker.alert", "headline.mandateBreach.title",
			"headline.mandateBreach.body", "crisis",
			"-" + SmaFormat.pct_plain(float(res.get("maxDrawdownPct", 0.0)), 1), "fund", {
				"client": I18n.t(String(bdef["nameKey"])),
				"dd": SmaFormat.pct_plain(float(res.get("maxDrawdownPct", 0.0)), 2),
			})
	elif float(res.get("drawdownPct", 0.0)) >= SmaFastForward.MANDATE_WARNING_PCT:
		_mark_jump_event("mandateWarning", {"pct": SmaFormat.pct_plain(float(res["drawdownPct"]), 1)})


func _check_price_alerts() -> void:
	if exchange == null:
		return
	if int(exchange.state.get("second", 0)) % 10 != 0:
		return
	if SmaAlerts.active_count(alerts) <= 0:
		return
	var prices: Dictionary = {}
	for entry in SmaAlerts.all(alerts):
		if not bool(entry.get("active", false)):
			continue
		var ticker := String(entry.get("ticker", ""))
		if ticker == "" or prices.has(ticker):
			continue
		var company: Dictionary = exchange.state["companies"].get(ticker, {})
		if company.is_empty():
			continue
		prices[ticker] = float(company.get("last", 0.0))
	if prices.is_empty():
		return
	var triggered := SmaAlerts.check(alerts, prices,
		int(exchange.state["dayIndex"]), int(exchange.state["second"]))
	if triggered.is_empty():
		return
	_mark_jump_event("priceAlert", {"ticker": String(triggered[0].get("ticker", ""))})
	if triggered.size() == 1:
		var alert: Dictionary = triggered[0]
		toast_requested.emit(I18n.t("toast.priceAlert", {
			"ticker": String(alert.get("ticker", "")),
			"direction": I18n.t("alerts.%s" % String(alert.get("side", "above"))),
			"price": SmaFormat.money(float(alert.get("price", 0.0))),
		}))
	else:
		toast_requested.emit(I18n.t("toast.priceAlertsMultiple", {
			"count": triggered.size()}))
	price_alert_triggered.emit(triggered.size())
	state_changed.emit("alerts")


func set_speed(next_speed: int) -> void:
	if opening_gap_active or not SPEEDS.has(next_speed):
		return
	speed = next_speed
	settings["speed"] = next_speed


func set_locale(value: String) -> void:
	settings["locale"] = value if value in I18n.LOCALES else I18n.FALLBACK
	save_preferences(["locale"])
	I18n.set_locale(settings["locale"])


func set_auto_close_recap(value: bool) -> void:
	settings.autoCloseRecap = value
	save_preferences(["autoCloseRecap"])


func pending_close_recap_dialog() -> bool:
	return started and not last_close_recap.is_empty() and settings.get("autoCloseRecap", true) \
		and not is_fast_forwarding() and not is_jumping_to_event() and not sandbox_mode and not daily_sprint_active \
		and not is_cutscene_active() and not is_story_paused() and not narrative.is_active() \
		and DisplayServer.get_name() != "headless"


func set_reduced_motion(value: bool) -> void:
	settings["reducedMotion"] = value
	save_preferences(["reducedMotion"])


func set_show_pixel_office(value: bool) -> void:
	set_pixel_office_mode("auto" if value else "hidden")


func pixel_office_mode() -> String:
	if not bool(settings.get("showPixelOffice", true)):
		return "hidden"
	var mode: Variant = settings.get("pixelOfficeMode", "auto")
	return String(mode) if mode in ["auto", "expanded", "hidden"] else "auto"


func set_pixel_office_mode(value: String) -> void:
	var mode := value if value in ["auto", "expanded", "hidden"] else "auto"
	settings["pixelOfficeMode"] = mode
	settings["showPixelOffice"] = mode != "hidden"
	save_preferences(["pixelOfficeMode", "showPixelOffice"])
	state_changed.emit("display")


func set_layout(value: String) -> void:
	var layout := value if ["beginner", "advanced"].has(value) else "beginner"
	settings["layout"] = layout
	_apply_layout(layout)
	layout_changed.emit()
	save_preferences(["layout"])


func set_nav_mode(mode: String) -> void:
	if mode not in ["guided", "full"] or settings.get("navMode") == mode:
		return
	settings["navMode"] = mode
	save_game(false)
	state_changed.emit("nav_mode")


func _apply_layout(value: String) -> void:
	SmaUiTheme.set_density(0.88 if value == "advanced" else 1.0)


func set_theme(value: String) -> void:
	var next_theme := value if ["pixel", "dark", "light"].has(value) else "dark"
	settings["theme"] = next_theme
	settings["pixelMigrated"] = true
	SmaUiTheme.set_theme_mode(next_theme)
	theme_changed.emit()
	save_preferences(["theme"])


func set_color_scheme(value: String) -> void:
	var scheme := value if ["intl", "cn", "colorblind"].has(value) else "intl"
	settings["colorScheme"] = scheme
	SmaUiTheme.set_color_scheme(scheme)
	theme_changed.emit()
	save_preferences(["colorScheme"])


func set_font_scale(value: String) -> void:
	var preset := SmaUiTheme.normalise_font_preset(value)
	settings["fontScale"] = preset
	SmaUiTheme.set_font_preset(preset)
	theme_changed.emit()
	save_preferences(["fontScale"])


func set_audio_volume(key: String, value: float, persist: bool = true) -> void:
	if not ["masterVolume", "musicVolume", "sfxVolume", "ambientVolume"].has(key):
		return
	settings[key] = clampf(value, 0.0, 1.0)
	_apply_audio_settings()
	if persist:
		save_preferences([key])


func set_muted(value: bool) -> void:
	settings["muted"] = value
	_apply_audio_settings()
	save_preferences(["muted"])


func _apply_audio_settings() -> void:
	var audio := get_node_or_null("/root/Sfx")
	if audio != null and audio.has_method("apply_settings"):
		audio.apply_settings(settings)


func set_display_mode(value: String) -> void:
	settings["displayMode"] = SmaDisplay.normalise_mode(value)
	apply_display()
	save_preferences(["displayMode"])
	state_changed.emit("display")


func set_window_preset(value: String) -> void:
	settings["windowPreset"] = SmaDisplay.normalise_preset(value)
	apply_display()
	save_preferences(["windowPreset"])
	state_changed.emit("display")


func set_ui_scale(value: String) -> void:
	settings["uiScale"] = SmaDisplay.normalise_ui_scale(value)
	if DisplayServer.get_name() != "headless":
		var window := get_window()
		if window != null:
			_apply_ui_scale(window, DisplayServer.window_get_size())
	save_preferences(["uiScale"])
	state_changed.emit("display")


## Applies the stored window mode/size. The project's canvas_items stretch mode
## scales the 1440x900 layout to the window; SMA_KEEP_WINDOW=1 lets screenshot
## runs keep --resolution.
func apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var window := get_window()
	if window == null:
		return
	if OS.has_feature("web"):
		if String(settings.get("displayMode", "windowed")) == "fullscreen":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		_apply_ui_scale(window, DisplayServer.window_get_size())
		return
	window.min_size = SmaDisplay.MIN_SIZE
	var usable := DisplayServer.screen_get_usable_rect()
	var keep_window := OS.get_environment("SMA_KEEP_WINDOW") == "1"
	if keep_window:
		_apply_ui_scale(window, DisplayServer.window_get_size())
		return
	var resolved := SmaDisplay.resolve_display(
		String(settings.get("displayMode", "windowed")),
		String(settings.get("windowPreset", "auto")), usable)
	if String(resolved["mode"]) == "fullscreen":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_apply_ui_scale(window, DisplayServer.screen_get_size())
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var target: Vector2i = resolved["size"]
	DisplayServer.window_set_size(target)
	var actual := DisplayServer.window_get_size()
	DisplayServer.window_set_position(SmaDisplay.centered_position(usable, actual))
	_apply_ui_scale(window, actual)


func _apply_ui_scale(window: Window, window_size: Vector2i) -> void:
	window.content_scale_factor = SmaDisplay.resolve_ui_scale(
		String(settings.get("uiScale", "auto")), window_size)


func toggle_pause() -> void:
	if not started or opening_gap_active or _story_pause or _fast_forward_active or is_career_suspended():
		return
	paused = not paused
	state_changed.emit("clock")


func set_paused(value: bool) -> void:
	if not started or opening_gap_active or (not value and is_career_suspended()):
		return
	paused = value
	state_changed.emit("clock")


func record_scenario_drill(run: Dictionary) -> bool:
	var outcome := SmaScenarioDrills.award_completion(academy, run, get_day())
	if not bool(outcome.get("ok", false)):
		return false
	if not sandbox_mode and not daily_sprint_active:
		_office_drill_day = get_day()
	var xp_gained := int(outcome.get("xpGained", 0))
	if xp_gained > 0 and not _fast_forward_active:
		toast_requested.emit(I18n.t("drill.completedToast", {
			"title": I18n.t("drill.%s.title" % String(outcome["id"])),
			"xp": xp_gained,
		}))
		sound_requested.emit("quiz_pass")
	for done_id: String in outcome.get("completedUnits", []):
		toast_requested.emit(I18n.t("toast.unitComplete"))
		_award_unit_scholarship(done_id)
		if narrative != null:
			narrative.handle_event("unit_completed", {"unit_id": done_id})
	if exchange != null:
		var achievements := SmaAcademy.evaluate_achievements(academy, academy_snapshot())
		_record_achievements(achievements)
	academy_changed.emit()
	state_changed.emit("drill")
	return save_game(false)


func step_minute() -> void:
	if not started or opening_gap_active or black_friday_active or scenario_drill_active or _story_pause or exchange == null or _fast_forward_active:
		return
	if is_career_suspended():
		return
	paused = true
	_advance_steps(60)
	tick.emit()
	state_changed.emit("clock")


func step_day() -> void:
	if not _can_fast_forward():
		return
	_start_fast_forward(1)


func jump_to_next_event(max_days: int = SmaFastForward.MAX_JUMP_DAYS) -> bool:
	if not _can_fast_forward():
		return false
	var limit := SmaFastForward.day_limit(max_days)
	_jump = {
		"startDay": get_day(), "startEquity": get_equity(), "limit": limit, "events": {},
		"marketEvent": String(active_market_event().get("id", "")),
		"promotion": bool(career_progress().get("ready", false)),
		"rivalMargin": is_rival_gu_margin_called(),
	}
	_start_fast_forward(limit)
	return true


func _can_fast_forward() -> bool:
	return started and exchange != null and not (_fast_forward_active or _story_pause \
		or opening_gap_active or black_friday_active or scenario_drill_active or is_career_suspended())


func _start_fast_forward(days: int) -> void:
	paused = true
	_fast_forward_total = days * SmaExchange.SESSION_SECONDS - int(exchange.state["second"])
	_fast_forward_remaining = _fast_forward_total
	_fast_forward_active = true
	fast_forward_started.emit()
	fast_forward_progress.emit(0.0)


func cancel_fast_forward() -> void:
	if _fast_forward_active:
		_end_fast_forward(true)


func set_jump_daily_move(threshold: float) -> void:
	if SmaFastForward.is_move_setting(threshold):
		settings["ffStopDailyMovePct"] = threshold
		save_game(false)


func _mark_jump_event(reason: String, params: Dictionary = {}) -> void:
	if not _jump.is_empty() and not _jump["events"].has(reason):
		_jump["events"][reason] = params


func _collect_jump_open_events(day: int) -> void:
	if has_opening_desk() and day == SmaEarnings.OPENING_PREVIEW_DAY:
		_mark_jump_event("openingPreview")
	if day == FIRST_MANDATE_DAY and opening_mandate_available():
		_mark_jump_event("openingMandate")
	var tracked := watchlist()
	for account: Variant in [exchange.state["account"], fund.get("account"), mandate]:
		if not account is Dictionary:
			continue
		for key in ["positions", "shorts"]:
			for ticker in account.get(key, {}):
				if not tracked.has(ticker):
					tracked.append(ticker)
	for event: Dictionary in exchange.news_today():
		if event.get("kind") == "earnings" and tracked.has(event.get("ticker")):
			_mark_jump_event("earnings", {"ticker": String(event["ticker"])})
	if day % SmaCalendar.QUARTER_DAYS == 0:
		for ticker in tracked:
			var company: Dictionary = exchange.state["companies"].get(ticker, {})
			if not bool(company.get("delisted", false)) and not bool(company.get("isEtf", false)) \
					and float(company.get("company", {}).get("financials", {}).get("dividendPerShare", 0.0)) > 0.0:
				_mark_jump_event("dividend", {"ticker": String(ticker)})
	var market_event := String(active_market_event().get("id", ""))
	if not market_event.is_empty() and market_event != _jump["marketEvent"]:
		_mark_jump_event("marketEvent")
	_jump["marketEvent"] = market_event
	if not last_close_recap.get("catalysts", []).is_empty():
		_mark_jump_event("catalyst")
	if not exchange.state.get("optionSettlements", []).is_empty():
		_mark_jump_event("optionExpiry")
	if not _jump["rivalMargin"] and is_rival_gu_margin_called():
		_mark_jump_event("rivalMargin")
	var promotion := bool(career_progress().get("ready", false))
	if promotion and not _jump["promotion"]:
		_mark_jump_event("promotion")
	_jump["promotion"] = promotion
	var move := float(last_close_recap.get("pnlPct", 0.0))
	if SmaFastForward.meets_daily_move(move, float(settings["ffStopDailyMovePct"])):
		_mark_jump_event("dailyMove", {"pct": SmaFormat.pct(move)})


func _process_fast_forward() -> void:
	if exchange == null:
		_end_fast_forward()
		return
	# Chunking keeps the window responsive; skipping quote-only 1m samples
	# (which finalize_day discards) keeps full-day fast-forward fast and exact.
	var start_day := get_day()
	var start_second := int(exchange.state["second"])
	var left_today := SmaExchange.SESSION_SECONDS - start_second
	var chunk := mini(mini(1200, left_today), _fast_forward_remaining)
	if chunk > 0:
		_advance_steps(chunk, false)
		var elapsed := (get_day() - start_day) * SmaExchange.SESSION_SECONDS \
			+ int(exchange.state["second"]) - start_second
		_fast_forward_remaining -= elapsed
	var progress := 1.0 - float(_fast_forward_remaining) / float(maxi(1, _fast_forward_total))
	fast_forward_progress.emit(progress)
	if _jump.is_empty():
		tick.emit()
	if _story_pause:
		_mark_jump_event("story")
	if _fast_forward_remaining <= 0 or _story_pause or is_career_suspended() \
			or (not _jump.is_empty() and not _jump["events"].is_empty()):
		_end_fast_forward()


func _end_fast_forward(cancelled: bool = false) -> void:
	var settled:bool = _jump.get("events",{}).has("mandateComplete")
	var result: Dictionary = {}
	if not _jump.is_empty():
		result = SmaFastForward.result(_jump["events"], get_day() - int(_jump["startDay"]),
			get_equity() - float(_jump["startEquity"]), int(_jump["limit"]), cancelled)
		_jump.clear()
	_fast_forward_active = false
	_fast_forward_remaining = 0
	if not result.is_empty():
		last_close_recap["jump"] = result
		if settled:
			_bridge_stories()
		save_game(false)
		fast_forward_stopped.emit(result)
		toast_requested.emit(jump_result_text(result))
	fast_forward_progress.emit(1.0)
	fast_forward_finished.emit()
	if not _pending_headline.is_empty():
		var queued := _pending_headline
		_pending_headline = {}
		headline_requested.emit(queued)
	state_changed.emit("clock")
	_offer_milestone_story()


func _milestone_career() -> bool:
	return started and exchange != null and narrative != null and not sandbox_mode \
		and not daily_sprint_active and not opening_gap_active and not black_friday_active and not scenario_drill_active


func _offer_milestone_story() -> bool:
	if _fast_forward_active or _settling_session or _story_pause or not _milestone_career():
		return false
	if not narrative.start_pending_milestone():
		return false
	save_game(false)
	return true


func jump_result_text(result: Dictionary) -> String:
	return I18n.t("jump.summary", {"days": int(result["daysAdvanced"]),
		"reason": I18n.t(String(result["stopReasonKey"]), result["stopParams"]),
		"pnl": SmaFormat.signed_money(float(result["equityDelta"]))})


func is_jumping_to_event() -> bool:
	return not _jump.is_empty()


func is_fast_forwarding() -> bool:
	return _fast_forward_active


func is_story_paused() -> bool:
	return _story_pause


func is_market_open() -> bool:
	if exchange == null:
		return false
	return int(exchange.state["second"]) < SmaExchange.SESSION_SECONDS


# ---------------------------------------------------------------------------
# Actions
# ---------------------------------------------------------------------------

func market_lock_info(ticker: String) -> Dictionary:
	if exchange == null or sandbox_mode:
		return {"locked": false, "ticker": ticker}
	var symbol := ticker.to_upper()
	var day := get_day()
	if SmaEtfs.is_etf(symbol):
		return SmaAcademy.market_lock_info(academy, symbol, SmaEtfs.ETF_SECTOR, true, day)
	var company := SmaCompanyCatalog.get_company(symbol)
	if company.is_empty():
		return {"locked": false, "ticker": symbol}
	return SmaAcademy.market_lock_info(academy, symbol,
		String(company.get("sector", "")), false, day)


func _tool_lock_error(error_key: String) -> Dictionary:
	last_error = error_key
	order_rejected.emit(last_error)
	return {"ok": false, "error": error_key}


func _order_tool_error(ticker: String, params: Dictionary) -> Dictionary:
	var order_type := String(params.get("type", "market"))
	if order_type == "limit" and not academy_is_tool_unlocked("order.limit"):
		return _tool_lock_error("order.limitLocked")
	if order_type in ["stop", "stopLimit", "trailing"] \
			and not academy_is_tool_unlocked("order.stop"):
		return _tool_lock_error("order.stopLocked")
	var action := SmaExchange.resolve_order_action(
		String(params.get("side", "")), String(params.get("action", "")))
	if action == "openShort" and not academy_is_tool_unlocked("trade.short"):
		return _tool_lock_error("order.shortLocked")
	if action == "openLong" and not academy_is_tool_unlocked("trade.margin"):
		var qty := int(floor(float(params.get("qty", 0))))
		if qty > 0:
			var executable: Variant = exchange.player_executable_price(ticker, "buy")
			var price := float(executable if executable != null else exchange.quote(ticker).get("last", 0.0))
			if order_type == "limit":
				price = float(params.get("limitPrice", price))
			elif order_type == "stop" or order_type == "stopLimit":
				price = float(params.get("stopPrice", price))
			var needed := qty * price * (1.0 + exchange.fee_bps / 10000.0)
			if is_finite(needed) and needed > exchange.available_cash() + 1e-6:
				return _tool_lock_error("order.marginLocked")
	return {}


func effective_buying_power() -> float:
	if exchange == null:
		return 0.0
	if not academy_is_tool_unlocked("trade.margin"):
		return maxf(0.0, exchange.available_cash())
	var snapshot := SmaMargin.margin_snapshot(exchange.state)
	return maxf(0.0, float(snapshot.get("buyingPower", 0.0)))


func _market_lock_error(ticker: String) -> Dictionary:
	var lock := market_lock_info(ticker)
	if not bool(lock.get("locked", false)):
		return {}
	last_error = "order.marketLocked"
	order_rejected.emit(last_error)
	return {"ok": false, "error": "order.marketLocked", "lock": lock}


## Reducing an existing position must always stay possible, even if a save was
## created before the sector became progressive.
func _order_reduces_position(ticker: String, params: Dictionary) -> bool:
	if exchange == null:
		return false
	var symbol := ticker.to_upper()
	var account: Dictionary = exchange.state["account"]
	var side := String(params.get("side", ""))
	var action := String(params.get("action", ""))
	# An explicit action wins: an inconsistent side must not turn an opening
	# order into an allowed close.
	if action != "":
		if action == "closeLong":
			return int(account.get("positions", {}).get(symbol, {}).get("qty", 0)) > 0
		if action == "closeShort":
			return int(account.get("shorts", {}).get(symbol, {}).get("qty", 0)) > 0
		return false
	if side == "sell":
		return int(account.get("positions", {}).get(symbol, {}).get("qty", 0)) > 0
	if side == "cover":
		return int(account.get("shorts", {}).get(symbol, {}).get("qty", 0)) > 0
	return false


func _reject_order(error: String) -> Dictionary:
	last_error = error
	order_rejected.emit(error)
	return {"ok": false, "error": error}


func _execute_stock_order(params: Dictionary, bot_trade: bool = false) -> Dictionary:
	if is_career_suspended():
		return _reject_order("wallet.reviewTradingBlocked")
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var ticker := String(params.get("ticker", "")).to_upper()
	if exchange.state["companies"].has(ticker) and exchange.is_trading_halted(ticker):
		return _reject_order("order.halted")
	if not _order_reduces_position(ticker, params):
		var lock_error := _market_lock_error(ticker)
		if not lock_error.is_empty():
			return lock_error
	var tool_error := _order_tool_error(ticker, params)
	if not tool_error.is_empty():
		return tool_error
	var action := SmaExchange.resolve_order_action(
		String(params.get("side", "")), String(params.get("action", "")))
	if action == "closeLong" and not bot_trade and int(params.get("qty", 0)) > manual_available_shares(ticker):
		return _reject_order("order.insufficientShares")
	if action == "closeShort" and not bot_trade and int(params.get("qty", 0)) > manual_available_short_shares(ticker):
		return _reject_order("order.insufficientShortShares")
	var order := params
	var tilted: bool = career.get("mindset", {}).get("state") == "tilted" and action.begins_with("open")
	if bot_trade or tilted:
		order = params.duplicate()
		if bot_trade:
			order["excludeSelf"] = true
		elif tilted:
			order["tiltedEntry"] = true
	var result := exchange.submit_order(order)
	if not bool(result.get("ok", false)):
		_reject_order(String(result.get("error", "order.invalid")))
	return result


func _finish_stock_orders(fill_start: int, reason: String = "order", save_always: bool = false) -> void:
	var fills: Array = exchange.last_player_fills.slice(fill_start)
	exchange.clear_player_fills()
	_record_personal_mkt_hedges(fills)
	for fill in fills:
		_record_intro_fill(fill)
		_record_mindset_fill(fill)
		_emit_trade_fill(fill)
	if not fills.is_empty():
		_sample_intro_open_loss()
		academy_sync_practice()
	if save_always or not fills.is_empty():
		sync_quests()
		save_game(false)
	_sync_achievements()
	state_changed.emit(reason)


func submit_order(params: Dictionary) -> Dictionary:
	var fill_start := exchange.last_player_fills.size() if exchange != null else 0
	var result := _execute_stock_order(params)
	if bool(result.get("ok", false)):
		if str(params.get("type","")).begins_with("stop"):
			career.quests.facts.protected = true
		_finish_stock_orders(fill_start)
	return result


func option_chain(ticker: String) -> Dictionary:
	if exchange == null:
		return {}
	return exchange.option_chain(ticker)


func option_fee(contract: Dictionary, qty: int) -> float:
	if exchange == null:
		return 0.0
	return exchange.option_fee(contract, qty)


func option_rows() -> Array:
	if exchange == null:
		return []
	return exchange.option_rows()


func option_portfolio_greeks() -> Dictionary:
	if exchange == null:
		return SmaOptions.portfolio_greeks({}, {}, 0)
	return SmaOptions.portfolio_greeks(exchange.state["account"], exchange._option_spots(),
		get_day(), exchange._macro_rate())


func option_collateral() -> float:
	if exchange == null:
		return 0.0
	return exchange.option_collateral()


func available_option_cash() -> float:
	if exchange == null:
		return 0.0
	return exchange.available_option_cash()


func available_covered_shares(ticker: String) -> int:
	if exchange == null:
		return 0
	return maxi(0, exchange.available_covered_shares(ticker)
		- SmaQuantBots.assigned_shares(SmaBotController.stored(self), ticker.to_upper()))


func buy_option(ticker: String, option_type: String, strike: float, expiry_day: int,
		qty: int) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	if is_career_suspended():
		return _reject_order("wallet.reviewTradingBlocked")
	var lock_error := _market_lock_error(ticker)
	if not lock_error.is_empty():
		return lock_error
	if not academy_is_tool_unlocked("options.trade"):
		return {"ok": false, "error": "error.optionsLocked"}
	var result := exchange.buy_option(ticker, option_type, strike, expiry_day, qty)
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "error.priceInvalid"))
		order_rejected.emit(last_error)
		return result
	_record_protective_put(result["trade"])
	save_game(false)
	academy_sync_practice()
	if narrative != null:
		narrative.handle_event("option_traded", {"ticker": ticker, "type": option_type, "strike": strike, "qty": qty})
	_push_side_comment("note_option", "story.char.zhou_heng.name", "note.optionTheta")
	state_changed.emit("option")
	return result


func close_option(key: String, qty: int) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	if is_career_suspended():
		return _reject_order("wallet.reviewTradingBlocked")
	var result := exchange.close_option(key, qty)
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "error.noOptionPosition"))
		order_rejected.emit(last_error)
		return result
	save_game(false)
	academy_sync_practice()
	if narrative != null:
		narrative.handle_event("option_traded", {"key": key, "qty": qty})
	state_changed.emit("option")
	return result


func option_style() -> String:
	if exchange == null:
		return "european"
	return exchange.option_style()


func set_option_style(style: String) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var result := exchange.set_option_style(style)
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "exchange.error.option.style"))
		order_rejected.emit(last_error)
		return result
	save_game(false)
	state_changed.emit("option")
	return result


func exercise_option(key: String, qty: int) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var result := exchange.exercise_option(key, qty)
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "exchange.error.option.noPosition"))
		order_rejected.emit(last_error)
		return result
	_reconcile_quant_bots()
	save_game(false)
	academy_sync_practice()
	if narrative != null:
		narrative.handle_event("option_traded", {"key": key, "qty": qty})
	state_changed.emit("option")
	return result


func sell_option(ticker: String, option_type: String, strike: float, expiry_day: int,
		qty: int) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var lock_error := _market_lock_error(ticker)
	if not lock_error.is_empty():
		return lock_error
	if not academy_is_tool_unlocked("options.trade"):
		return {"ok": false, "error": "error.optionsLocked"}
	if not academy_is_tool_unlocked("options.sell"):
		return {"ok": false, "error": "error.optionsSellLocked"}
	var result := exchange.sell_option(ticker, option_type, strike, expiry_day, qty,
		available_covered_shares(ticker))
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "error.insufficientOptionCollateral"))
		order_rejected.emit(last_error)
		return result
	save_game(false)
	academy_sync_practice()
	if narrative != null:
		narrative.handle_event("option_traded", {"ticker": ticker, "type": option_type, "strike": strike, "qty": qty})
	_push_side_comment("note_option", "story.char.zhou_heng.name", "note.optionTheta")
	state_changed.emit("option")
	return result


func open_option_strategy(strategy_id: String, ticker: String, expiry_days: int,
		qty: int) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var lock_error := _market_lock_error(ticker)
	if not lock_error.is_empty():
		return lock_error
	if not academy_is_tool_unlocked("options.trade") \
			or not academy_is_tool_unlocked("options.sell"):
		return {"ok": false, "error": "error.optionsSellLocked"}
	var quantity := maxi(1, int(qty))
	var chain := exchange.option_chain(ticker)
	var strategy: Dictionary = SmaOptionStrategies.build(
		strategy_id, chain, expiry_days, quantity)
	if strategy.is_empty():
		return {"ok": false, "error": "error.contractNotFound"}
	var fees := 0.0
	for leg in strategy["legs"]:
		fees += exchange.option_fee(leg["contract"], int(leg["qty"]))
	var epsilon := 0.000000001
	match strategy_id:
		"coveredCall":
			if available_covered_shares(ticker) < SmaOptions.CONTRACT_SIZE * quantity:
				return {"ok": false, "error": "error.needCoveredShares"}
		"cashSecuredPut":
			var put: Dictionary = strategy["legs"][0]["contract"]
			var needed := float(put["strike"]) * SmaOptions.CONTRACT_SIZE * quantity
			if needed > exchange.available_option_cash() + epsilon:
				return {"ok": false, "error": "error.insufficientOptionCollateral"}
		_:
			var cash_needed := maxf(0.0, float(strategy["netCost"])) + fees
			if cash_needed > exchange.available_cash() + epsilon:
				return {"ok": false, "error": "error.insufficientCash"}
	var legs: Array = strategy["legs"].duplicate(true)
	legs.sort_custom(func(a, b):
		return String(a.get("side", "")) == "sell" and String(b.get("side", "")) == "buy")
	var result: Dictionary = exchange.execute_option_legs(legs)
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "error.contractNotFound"))
		order_rejected.emit(last_error)
		return result
	result["strategy"] = strategy
	for trade: Dictionary in result["trades"]:
		_record_protective_put(trade)
	save_game(false)
	academy_sync_practice()
	if narrative != null:
		narrative.handle_event("option_traded", {"ticker": ticker, "strategy": strategy_id})
	state_changed.emit("option")
	return result


func futures_chain(ticker: String) -> Dictionary:
	if exchange == null:
		return {}
	return exchange.futures_chain(ticker)


func futures_fee(contract: Dictionary, qty: int) -> float:
	if exchange == null:
		return 0.0
	return exchange.futures_fee(contract, qty)


func futures_rows() -> Array:
	if exchange == null:
		return []
	return exchange.futures_rows()


func futures_margin() -> float:
	if exchange == null:
		return 0.0
	return exchange.futures_margin()


func available_futures_cash() -> float:
	if exchange == null:
		return 0.0
	return exchange.available_futures_cash()


func futures_position_risk() -> Dictionary:
	if exchange == null:
		return {}
	return SmaFutures.position_risk_summary(exchange.state["account"], exchange._futures_spots(),
		exchange.available_cash(), get_day(), exchange._macro_rate())


func open_future(ticker: String, expiry_days: int, side: String, qty: int) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	if is_career_suspended():
		return _reject_order("wallet.reviewTradingBlocked")
	var lock_error := _market_lock_error(ticker)
	if not lock_error.is_empty():
		return lock_error
	if not academy_is_tool_unlocked("trade.futures"):
		return {"ok": false, "error": "error.futuresLocked"}
	var result := exchange.open_future(ticker, expiry_days, side, qty)
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "error.insufficientFuturesMargin"))
		order_rejected.emit(last_error)
		return result
	career.quests.facts.crossAsset = true
	save_game(false)
	academy_sync_practice()
	if narrative != null:
		narrative.handle_event("futures_traded", {"ticker": ticker, "side": side, "qty": qty})
	state_changed.emit("futures")
	return result


func close_future(key: String, qty: int) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	if is_career_suspended():
		return _reject_order("wallet.reviewTradingBlocked")
	var result := exchange.close_future(key, qty)
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "error.noFuturesPosition"))
		order_rejected.emit(last_error)
		return result
	save_game(false)
	academy_sync_practice()
	if narrative != null:
		narrative.handle_event("futures_traded", {"key": key, "qty": qty})
	state_changed.emit("futures")
	return result


func macro_snapshot() -> Dictionary:
	if exchange == null:
		return {}
	return exchange.macro_world()


func news_items() -> Array:
	if exchange == null:
		return []
	return exchange.news_items()


func earnings_calendar(limit: int = 3) -> Array:
	if exchange == null:
		return []
	return SmaEarnings.upcoming(exchange.state, get_day(), limit)


func corporate_actions(limit: int = 8) -> Array:
	return exchange.corporate_actions(limit) if exchange != null else []


func rights_offerings() -> Array:
	return exchange.rights_offerings() if exchange != null else []


func subscribe_rights(offering_id: String) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var result := exchange.subscribe_rights(offering_id)
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "corporate.errorUnknown"))
		order_rejected.emit(last_error)
		return result
	toast_requested.emit(I18n.t("toast.rightsSubscribed", {
		"qty": int(result.get("qty", 0))}))
	save_game(false)
	state_changed.emit("corporate")
	return result


func decline_rights(offering_id: String) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var result := exchange.decline_rights(offering_id)
	if not bool(result.get("ok", false)):
		return result
	toast_requested.emit(I18n.t("toast.rightsDeclined"))
	save_game(false)
	state_changed.emit("corporate")
	return result


func review_summary() -> Dictionary:
	if exchange == null:
		return {}
	return SmaReview.summary(exchange.state["account"], exchange.equity(),
		int(exchange.state["dayIndex"]))


func portfolio_risk() -> Dictionary:
	if exchange == null:
		return {}
	return SmaReview.portfolio_risk(exchange.state["account"], exchange.equity(),
		exchange.position_rows(), exchange.short_rows())


func behavioral_diagnostics() -> Dictionary:
	if exchange == null:
		return {}
	return SmaReview.behavioral_diagnostics(exchange.state["account"], exchange.equity(),
		get_day(), exchange.state.get("companies", {}),
		SmaMindset.discipline_points(career.get("mindset", {}), get_day() - SmaCareer.EVAL_INTERVAL, get_day()))


func active_market_event() -> Dictionary:
	if exchange == null or sandbox_mode:
		return {}
	return SmaMarketEvents.active_event(exchange.state, academy)


func desk_intelligence() -> Array[Dictionary]:
	if exchange == null or not started:
		return []
	var event := active_market_event()
	var kind := String(event.get("kind", ""))
	var catalysts: Array = last_close_recap.get("catalysts", [])
	var catalyst_key := ""
	if kind in ["short_report", "short_squeeze", "fomc"]:
		catalyst_key = kind
	var pending_redemption := false
	for request: Dictionary in fund.get("redemptions", []):
		if request.get("status", "pending") == "pending":
			pending_redemption = true
			break
	var flags: Dictionary = narrative.flags if narrative != null else {}
	var reflecting := office_rival_reflecting()
	var drawdown := 0.0
	if is_mandate_active():
		drawdown = float(mandate_metrics().get("drawdownPct", 0.0))
	var cards := SmaOffice.intelligence({
		"marketEvent": (not event.is_empty() and not event.get("resolved", false)) or not catalysts.is_empty(),
		"marketKind": catalyst_key,
		"fomcTomorrow": office_fomc_tomorrow(),
		"careerRisk": is_career_suspended() and career["riskReview"]["status"] == "pending",
		"fundRedemption": pending_redemption,
		"mandateWarning": drawdown >= SmaFastForward.MANDATE_WARNING_PCT,
		"promotion": bool(career_progress().get("ready", false)),
		"fundSetup": fund_unlocked() and not is_fund_active(),
		"rivalLead": not reflecting and int(flags.get(SmaRivals.LEAD_DAY, -99)) >= get_day() - 1,
	})
	var reactions: Array[Dictionary] = []
	if office_bear_pressure():
		reactions.append({"tipKey": "pixelOffice.reaction.bear.%s" % String(fund["strategy"]),
			"char": "su_he", "page": "fund"})
	if office_new_trophy():
		reactions.append({"tipKey": "pixelOffice.reaction.trophy", "char": "lin_lan", "page": "fund"})
	if reflecting:
		reactions.append({"tipKey": "desk.intel.rivalMargin", "char": "gu_yan", "page": "dashboard"})
	if not sandbox_mode and not daily_sprint_active and get_day() == _office_drill_day:
		reactions.append({"tipKey": "pixelOffice.reaction.drill", "char": "lin_lan"})
	var mindset: Dictionary = career.get("mindset", {})
	if String(mindset.get("state", "")) == "calm" and SmaMindset.discipline_points(mindset, get_day() - 1, get_day()) > 0:
		reactions.append({"tipKey": "pixelOffice.reaction.discipline", "char": "lao_chen"})
	for entry in reactions:
		entry["reaction"] = true
	reactions.append_array(cards)
	return reactions


func office_bear_pressure() -> bool:
	return is_fund_active() and bool(fund.get("bearStress", {}).get("active", false))


func _has_trophy_today() -> bool:
	var awards: Array = fund.get("awards", [])
	return not awards.is_empty() and int(awards[-1].get("day", -1)) == get_day() \
		and int(awards[-1].get("trophyCount", 0)) > 0


func office_new_trophy() -> bool:
	return celebrate_day == get_day() and _has_trophy_today()


func office_rival_reflecting() -> bool:
	if narrative == null or exchange == null:
		return false
	var call_day: Variant = narrative.flags.get("rival_margin_call", narrative.flags.get(SmaRivals.MARGIN_DAY, -1))
	if typeof(call_day) not in [TYPE_INT, TYPE_FLOAT]:
		call_day = narrative.flags.get(SmaRivals.MARGIN_DAY, -1)
	var elapsed := get_day() - int(call_day)
	return int(call_day) >= 0 and elapsed >= 0 and elapsed < 5


func has_pending_market_event() -> bool:
	if exchange == null or sandbox_mode:
		return false
	return SmaMarketEvents.has_pending_event(exchange.state, academy)


func _apply_market_catalysts() -> void:
	var updates := SmaMarketEvents.tick_active_catalysts(exchange.state, academy)
	if updates.is_empty():
		return
	var recap_rows: Array = []
	for update: Dictionary in updates:
		var story := exchange.apply_market_catalyst(update)
		recap_rows.append(story)
		toast_requested.emit(I18n.t("news.template.%s" % story["template"], {
			"company": story["ticker"], "offer": SmaFormat.money(story["offer"]),
		}))
	if not _pending_recap.is_empty():
		_pending_recap["catalysts"] = recap_rows
	exchange.record_equity_snapshot()


func resolve_market_event(choice_id: String) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var result := SmaMarketEvents.resolve(exchange.state, academy, choice_id,
		exchange.available_cash())
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "events.errorChoice"))
		order_rejected.emit(last_error)
		return result
	var res: Dictionary = result["resolution"]
	var delta := float(res.get("cashDelta", 0.0))
	if not is_zero_approx(delta):
		exchange.apply_cash_adjustment(delta, String(res.get("eventId", "mkt_event")))
	if SmaMarketCatalysts.is_live_kind(String(result["event"]["kind"])):
		toast_requested.emit(I18n.t("events.catalystIntent"))
	else:
		toast_requested.emit(I18n.t("events.resolvedToast", {
			"verdict": I18n.t(String(res.get("verdictKey", "events.verdict.neutral"))),
			"pnl": SmaFormat.signed_money(delta),
			"xp": int(res.get("xp", 0)),
		}))
	save_game(false)
	academy_changed.emit()
	state_changed.emit("market_event")
	return result


func office_perks() -> Dictionary:
	var perks := SmaOffice.active_perks(office)
	var staff := office_staff()
	if SmaFund.has_staff(staff, "quant"):
		perks["botSlots"] = int(perks["botSlots"]) + 1
	if SmaFund.has_staff(staff, "trader"):
		perks["executionImprovementPct"] = minf(15.0, float(perks["executionImprovementPct"]) + 5.0)
	if SmaAcademy.has_license(academy, "analyst"):
		perks["researchBonusPct"] = float(perks["researchBonusPct"]) + 25.0
	if exchange != null and SmaStaffSkills.twap_active(fund, get_day()):
		perks["executionImprovementPct"] = minf(20.0, float(perks["executionImprovementPct"]) + 10.0)
	var b_perks := SmaDeskBonds.active_perks(career.get("bonds", {}))
	perks["xpBonusPct"] = int(perks["xpBonusPct"]) + int(b_perks["xpBonusPct"])
	perks["researchBonusPct"] = float(perks["researchBonusPct"]) + float(b_perks["researchBonusPct"])
	perks["clientTrustBonus"] = float(perks["clientTrustBonus"]) + float(b_perks["clientTrustBonus"])
	perks["privateAllocationBonusPct"] = float(perks["privateAllocationBonusPct"]) + float(b_perks["privateAllocationBonusPct"])
	return perks


func office_perk_sources() -> Dictionary:
	var staff := office_staff()
	return SmaOffice.perk_sources(
		office,
		SmaFund.has_staff(staff, "quant"),
		SmaFund.has_staff(staff, "trader"),
		SmaAcademy.has_license(academy, "analyst"))


func office_staff() -> Array:
	return fund.get("employees", []) if is_fund_active() else fund.get("studioTeam", [])


func _advance_studio(day: int) -> void:
	if is_fund_active() or sandbox_mode:
		return
	var team := office_staff()
	SmaFund.advance_studio_payroll(team, wallet, day)
	if day % 5 != 0 or not SmaFund.has_staff(team, "research"):
		return
	var calendar := earnings_calendar(1)
	if calendar.is_empty() or calendar[0]["tickers"].is_empty():
		return
	var ticker := String(calendar[0]["tickers"][0])
	var quote := exchange.quote(ticker)
	var data := SmaFundamentals.live_valuation(ticker, float(quote.get("last", 0.0)), day,
		float(exchange.state["companies"].get(ticker, {}).get("splitFactor", 1.0)))
	fund["studioBrief"] = {"ticker": ticker, "reportDay": int(calendar[0]["day"]),
		"pe": data.get("pe")}
	state_changed.emit("fund")


func studio_concentration() -> Dictionary:
	if exchange == null:
		return {}
	var largest := {"ticker": "", "weight": 0.0}
	var equity := maxf(1.0, get_equity())
	for ticker: String in exchange.state["account"]["positions"]:
		var weight := get_position_qty(ticker) * float(exchange.quote(ticker).get("last", 0.0)) / equity
		if weight > float(largest["weight"]):
			largest = {"ticker": ticker, "weight": weight}
	return largest


func office_fomc_tomorrow() -> bool:
	if exchange == null or sandbox_mode or not office_perks()["hasGlobalEdge"]:
		return false
	var tomorrow := exchange.state.duplicate()
	tomorrow["dayIndex"] = get_day() + 1
	var event := SmaMarketEvents.active_event(tomorrow, academy)
	return event.get("kind") == "fomc" and not event.get("resolved", false) \
		and event.get("id") != active_market_event().get("id")


func _sync_office_financial_perks() -> void:
	var perks := office_perks()
	for key in ["executionImprovementPct", "redemptionGraceBonus", "clientTrustBonus", "privateAllocationBonusPct"]:
		fund[key] = perks[key]
	fund["stewardTrust"] = SmaAcademy.has_license(academy, "steward")


func claim_office_interaction(kind: String) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false}
	var day := int(exchange.state["dayIndex"])
	var milestones: Dictionary = academy.get("milestones", {})
	var checkins: Dictionary = milestones.get("officeCheckins", {}) \
		if typeof(milestones.get("officeCheckins")) == TYPE_DICTIONARY else {}
	var key := "%s:%d" % [kind, day]
	if bool(checkins.get(key, false)):
		return {"ok": false, "alreadyClaimed": true, "xp": 0}
	var perks := office_perks()
	var base_xp := 20 if kind == "coffee" else (18 if bool(perks.get("hasVisitorBonus", false)) else 12)
	var gained := SmaOffice.scaled_xp(office, base_xp)
	checkins[key] = true
	milestones["officeCheckins"] = checkins
	academy["milestones"] = milestones
	academy["xp"] = int(academy.get("xp", 0)) + gained
	save_game(false)
	academy_changed.emit()
	return {"ok": true, "alreadyClaimed": false, "xp": gained}


func _quant_bots_store() -> Dictionary:
	return SmaBotController.store_for(self)


func _save_quant_bots_store(store: Dictionary) -> void:
	SmaBotController.save_store(self, store)


func _reconcile_quant_bots() -> void:
	SmaBotController.reconcile(self)


func manual_available_shares(ticker: String) -> int:
	return SmaBotController.manual_available_shares(self, ticker)


func manual_available_short_shares(ticker: String) -> int:
	return SmaBotController.manual_available_short_shares(self, ticker)


func quant_bots_summary() -> Dictionary:
	return SmaBotController.summary(self)


func deploy_quant_bot(ticker: String, strategy: String, budget: float,
		stop_loss_pct: float, params: Dictionary = {}, intraday_stop: bool = false,
		direction: String = "long", pair_ticker: String = "") -> Dictionary:
	return SmaBotController.deploy(self, ticker, strategy, budget, stop_loss_pct,
		params, intraday_stop, direction, pair_ticker)


func toggle_quant_bot(bot_id: int) -> bool:
	return SmaBotController.toggle(self, bot_id)


func remove_quant_bot(bot_id: int, liquidate: bool = true) -> bool:
	return SmaBotController.remove(self, bot_id, liquidate)


func run_quant_bots_step(target_bot_id: int = -1, force_same_day: bool = false) -> Array:
	return SmaBotController.step(self, target_bot_id, force_same_day)


func journal_entries() -> Dictionary:
	var milestones: Dictionary = academy.get("milestones", {})
	return SmaJournal.normalize_store(milestones.get("tradeJournal", {}))


func set_journal_entry(fill_key: String, tag: String, note: String) -> void:
	if not started:
		return
	var milestones: Dictionary = academy.get("milestones", {})
	var cur := SmaJournal.normalize_store(milestones.get("tradeJournal", {}))
	var had := cur.has(fill_key)
	var updated := SmaJournal.set_entry(cur, fill_key, tag, note)
	milestones["tradeJournal"] = updated
	academy["milestones"] = milestones
	if not had and updated.has(fill_key):
		var bonus_xp := 10 if bool(office_perks().get("hasJournalBoost", false)) else 5
		bonus_xp = roundi(bonus_xp*origin_traits().reviewXpMult*academy.get("xpMult",1.0))
		academy["xp"] = int(academy.get("xp", 0)) + bonus_xp
		academy_changed.emit()
	save_game(false)
	state_changed.emit("journal")


func journal_summary() -> Dictionary:
	if exchange == null:
		return {"taggedCount": 0, "rows": [], "bestTag": {}, "worstTag": {}}
	var account: Dictionary = exchange.state["account"]
	var fills: Array = account.get("trades", account.get("fills", []))
	return SmaJournal.summarize_by_tag(fills, journal_entries())


func flash_trainer_stats() -> Dictionary:
	var milestones: Dictionary = academy.get("milestones", {})
	return SmaFlashTrainer.normalize_stats(milestones.get("flashTrainer", {}))


func flash_trainer_next_round(round_offset: int = 0, scenario_id: String = "") -> Dictionary:
	if exchange == null:
		return {"ok": false}
	var stats := flash_trainer_stats()
	var seed_txt := String(exchange.state.get("seed", "sma-seed"))
	var index := int(stats["roundIndex"]) + round_offset
	if not scenario_id.is_empty():
		return SmaFlashTrainer.generate_history_round(history.load_dataset(scenario_id), scenario_id, seed_txt, index)
	return SmaFlashTrainer.generate_round(exchange.state.get("companies", {}), seed_txt, index)


func flash_trainer_submit(round_data: Dictionary, choice: String) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false}
	var stats := flash_trainer_stats()
	var res := SmaFlashTrainer.settle(round_data, choice, stats)
	var gained_xp := SmaOffice.scaled_xp(office, int(res.get("xp", 0)))
	res["xp"] = gained_xp
	var milestones: Dictionary = academy.get("milestones", {})
	milestones["flashTrainer"] = res["stats"]
	academy["milestones"] = milestones
	academy["xp"] = int(academy.get("xp", 0)) + gained_xp
	save_game(false)
	academy_changed.emit()
	state_changed.emit("flash_trainer")
	return res


func review_timeline(limit: int = 12) -> Array:
	if exchange == null:
		return []
	return SmaReview.timeline(exchange.state["account"], limit)


func replay_max_day() -> int:
	return SmaReplay.max_day(exchange.state) if exchange != null else 0


func replay_snapshot(day: int) -> Dictionary:
	if exchange == null:
		return {}
	var latest := SmaReplay.max_day(exchange.state)
	var selected := clampi(day, 0, latest)
	return SmaReplay.snapshot(exchange.state, selected, exchange.equity() if selected == latest else NAN)


func market_index() -> float:
	return exchange.market_index() if exchange != null else 0.0


func market_index_change() -> float:
	return exchange.market_index_change() if exchange != null else 0.0


func macro_calendar() -> Array:
	return exchange.macro_calendar() if exchange != null else []


func global_markets() -> Array:
	return exchange.global_markets() if exchange != null else []


func bond_quotes() -> Array:
	return exchange.bond_quotes() if exchange != null else []


func multiasset_history(tab: String, asset_id: String, lookback: int = 60) -> Dictionary:
	if exchange == null:
		return {}
	var seed := String(exchange.state["seed"])
	var day := get_day()
	match tab:
		"bonds": return SmaBonds.history(asset_id, day, seed, lookback,SmaPresets.modifier(exchange.state,"rateOffset"))
		"fx": return SmaFx.history(asset_id, day, seed, lookback,SmaPresets.modifier(exchange.state,"rateOffset"))
		"commodities": return SmaCommodities.history(asset_id, day, seed, lookback,SmaPresets.modifier(exchange.state,"rateOffset"))
		"crypto": return SmaCrypto.history(asset_id, day, seed, lookback,SmaPresets.modifier(exchange.state,"rateOffset"))
		_: return {}


func bond_rows() -> Array:
	return exchange.bond_rows() if exchange != null else []


func buy_bond(bond_id: String, qty: int) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	if not multiasset_unlocked():
		return _tool_lock_error("order.multiassetLocked")
	var result := exchange.buy_bond(bond_id, qty)
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "deskBond.errorUnknown"))
		order_rejected.emit(last_error)
		return result
	_record_safe_haven(bond_id, float(result["price"]) * int(result["qty"]))
	save_game(false)
	_sync_achievements()
	state_changed.emit("multiasset")
	return result


func sell_bond(bond_id: String, qty: int) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var result := exchange.sell_bond(bond_id, qty)
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "deskBond.errorUnknown"))
		order_rejected.emit(last_error)
		return result
	save_game(false)
	state_changed.emit("multiasset")
	return result


func fx_quotes() -> Array:
	return exchange.fx_quotes() if exchange != null else []


func fx_rows() -> Array:
	return exchange.fx_rows() if exchange != null else []


func buy_fx(pair_id: String, units: int) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	if not multiasset_unlocked():
		return _tool_lock_error("order.multiassetLocked")
	var result := exchange.buy_fx(pair_id, units)
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "fx.errorUnknown"))
		order_rejected.emit(last_error)
		return result
	career.quests.facts.crossAsset = true
	save_game(false)
	_sync_achievements()
	state_changed.emit("multiasset")
	return result


func sell_fx(pair_id: String, units: int) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var result := exchange.sell_fx(pair_id, units)
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "fx.errorUnknown"))
		order_rejected.emit(last_error)
		return result
	save_game(false)
	state_changed.emit("multiasset")
	return result


func commodity_quotes() -> Array:
	return exchange.commodity_quotes() if exchange != null else []


func commodity_rows() -> Array:
	return exchange.commodity_rows() if exchange != null else []


func buy_commodity(commodity_id: String, qty: int) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	if not multiasset_unlocked():
		return _tool_lock_error("order.multiassetLocked")
	var result := exchange.buy_commodity(commodity_id, qty)
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "commodity.errorUnknown"))
		order_rejected.emit(last_error)
		return result
	_record_safe_haven(commodity_id, float(result["price"]) * int(result["qty"]))
	save_game(false)
	_sync_achievements()
	state_changed.emit("multiasset")
	return result


func sell_commodity(commodity_id: String, qty: int) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var result := exchange.sell_commodity(commodity_id, qty)
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "commodity.errorUnknown"))
		order_rejected.emit(last_error)
		return result
	save_game(false)
	state_changed.emit("multiasset")
	return result


func crypto_quotes() -> Array:
	return exchange.crypto_quotes() if exchange != null else []


func crypto_rows() -> Array:
	return exchange.crypto_rows() if exchange != null else []


func buy_crypto(crypto_id: String, units: float) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	if not multiasset_unlocked():
		return _tool_lock_error("order.multiassetLocked")
	var result := exchange.buy_crypto(crypto_id, units)
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "crypto.errorUnknown"))
		order_rejected.emit(last_error)
		return result
	save_game(false)
	_sync_achievements()
	state_changed.emit("multiasset")
	return result


func sell_crypto(crypto_id: String, units: float) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var result := exchange.sell_crypto(crypto_id, units)
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "crypto.errorUnknown"))
		order_rejected.emit(last_error)
		return result
	save_game(false)
	state_changed.emit("multiasset")
	return result


func statement_history(ticker: String, count: int = 8) -> Array:
	var day := int(exchange.state["dayIndex"]) if exchange != null else 0
	return SmaFundamentals.history(ticker.to_upper(), count, day)


func etf_nav(ticker: String) -> float:
	if exchange == null:
		return 0.0
	return SmaEtfs.nav(exchange.state["companies"], ticker)


func etf_holdings(ticker: String) -> Array:
	if exchange == null:
		return []
	return SmaEtfs.holdings_rows(exchange.state["companies"], ticker)


func etf_rows() -> Array:
	if exchange == null:
		return []
	var rows: Array = []
	for ticker in SmaEtfs.tickers():
		var quote: Dictionary = exchange.quote(ticker)
		var nav_value := SmaEtfs.nav(exchange.state["companies"], ticker)
		var last := float(quote.get("last", 0.0))
		var definition := SmaEtfs.definition(ticker)
		rows.append({
			"ticker": ticker,
			"name": String(definition.get("name", ticker)),
			"last": last,
			"nav": nav_value,
			"premium": SmaEtfs.premium(last, nav_value),
			"changePct": float(quote.get("changePct", 0.0)),
			"expenseRatio": float(definition.get("expenseRatio", 0.0)),
			"volume": int(quote.get("volume", 0)),
			"bid": quote.get("bid", null),
			"ask": quote.get("ask", null),
		})
	return rows


func _validate_oco_tools() -> Dictionary:
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	if not academy_is_tool_unlocked("order.limit"):
		return _tool_lock_error("order.limitLocked")
	if not academy_is_tool_unlocked("order.stop"):
		return _tool_lock_error("order.stopLocked")
	return {}


func submit_oco(params: Dictionary) -> Dictionary:
	var validation := _validate_oco_tools()
	if not validation.is_empty():
		return validation
	var ticker := String(params.get("ticker", "")).to_upper()
	if params.get("action", "closeLong") == "closeLong" \
			and int(params.get("qty", 0)) > manual_available_shares(ticker):
		return _reject_order("order.insufficientShares")
	if params.get("action") == "closeShort" and int(params.get("qty", 0)) > manual_available_short_shares(ticker):
		return _reject_order("order.insufficientShortShares")
	var fill_start := exchange.last_player_fills.size()
	var result := exchange.submit_oco(params)
	if result.get("ok",false):
		career.quests.facts.protected = true
	if not bool(result.get("ok", false)):
		_reject_order(String(result.get("error", "order.invalid")))
	if result.get("ok", false) or exchange.last_player_fills.size() > fill_start:
		_finish_stock_orders(fill_start, "order", true)
	return result


func submit_risk_bracket(ticker: String, side: String, qty: int, target: float, stop: float) -> Dictionary:
	var validation := _validate_oco_tools()
	if not validation.is_empty():
		return validation
	if side not in ["buy", "short"]:
		return _reject_order("order.invalid")
	var exit_action := "closeShort" if side == "short" else "closeLong"
	if not SmaExchange.valid_oco_prices(exit_action, target, stop):
		return _reject_order("order.oco")
	var executable: Variant = exchange.player_executable_price(ticker, "buy" if side == "buy" else "sell")
	if executable != null and (float(executable) <= minf(target, stop) or float(executable) >= maxf(target, stop)):
		return _reject_order("order.oco")
	var fill_start := exchange.last_player_fills.size()
	var entry := _execute_stock_order({"ticker": ticker, "side": side, "type": "market",
		"qty": qty, "excludeSelf": true})
	if not entry.get("ok", false):
		return entry
	var filled := int(entry["order"]["filledQty"])
	if filled <= 0:
		_finish_stock_orders(fill_start)
		return _reject_order("order.noLiquidity")
	var protection := exchange.submit_oco({"ticker": ticker, "action": exit_action,
		"qty": filled, "takeProfitPrice": target, "stopPrice": stop})
	var closed := int(protection.get("closedQty", 0))
	var protected := 0
	if protection.get("ok", false):
		closed = int(protection["orders"][0]["filledQty"])
		protected = filled - closed
		career.quests.facts.protected = true
	_finish_stock_orders(fill_start)
	return {"ok": true, "filledQty": filled, "closedQty": closed, "protectedQty": protected,
		"unprotectedQty": filled - closed - protected, "error": protection.get("error", "")}


func modify_order_price(order_id: String, new_price: float) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var order := exchange._find_order(order_id)
	if exchange.order_price_editable(order) and exchange.action_for_order(order) == "openLong" \
			and not academy_is_tool_unlocked("trade.margin"):
		var needed := int(order["remaining"]) * SmaFormat.round_to(new_price, 2) \
			* (1.0 + exchange.fee_bps / 10000.0)
		if is_finite(needed) and needed > exchange.available_cash(order_id) + 1e-6:
			return _tool_lock_error("order.marginLocked")
	var fill_start := exchange.last_player_fills.size()
	var result := exchange.modify_order_price(order_id, new_price)
	if not result.get("ok", false):
		return _reject_order(String(result["error"]))
	_finish_stock_orders(fill_start, "order", true)
	return result


func cancel_order(order_id: String) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var order_result := exchange.cancel_order(order_id)
	if not bool(order_result.get("ok", false)):
		last_error = String(order_result.get("error", "order.invalid"))
		order_rejected.emit(last_error)
		return order_result
	var order: Dictionary = order_result["order"]
	if int(order.get("botId", 0)) > 0:
		SmaBotController.disable_cancelled_stop(self, order_id)
	academy_sync_practice()
	save_game(false)
	state_changed.emit("order")
	return order_result


func quant_history(ticker: String) -> Array:
	if exchange == null:
		return []
	return SmaQuant.history_for(exchange, ticker)


func quant_backtest(config: Dictionary) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var normalized := SmaQuant.normalize_config(config)
	var ticker := String(normalized["ticker"])
	if ticker == "":
		ticker = selected_ticker
		normalized["ticker"] = ticker
	var candles := SmaQuant.history_for(exchange, ticker)
	var result := SmaQuant.run_backtest(candles,
		String(normalized["strategy"]), normalized["params"],
		float(normalized["initialCash"]), float(normalized["commission"]))
	if bool(result.get("ok", false)):
		career.quests.facts.backtest = true
		sync_quests()
		result["candles"] = candles
		result["ticker"] = ticker
		SmaAcademy.record_milestone(academy, "quant")
		_push_side_comment("note_quant", "story.char.chen_xi.name", "note.quantOverfit")
		_sync_achievements()
	return result


func quant_optimize(config: Dictionary) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var normalized := SmaQuant.normalize_config(config)
	var ticker := String(normalized["ticker"])
	if ticker == "":
		ticker = selected_ticker
	var result := SmaQuant.optimize(SmaQuant.history_for(exchange, ticker),
		String(normalized["strategy"]), normalized["params"],
		float(normalized["initialCash"]), float(normalized["commission"]),
		int(normalized["splitPct"]), String(normalized["objective"]))
	if bool(result.get("ok", false)):
		SmaAcademy.record_milestone(academy, "quant")
		_push_side_comment("note_quant", "story.char.chen_xi.name", "note.quantOverfit")
		_sync_achievements()
	return result


func quant_factor_research(factor: String, lookback: int) -> Dictionary:
	if exchange == null:
		return {"factor": factor, "lookback": lookback, "rows": [], "count": 0}
	SmaAcademy.record_milestone(academy, "quant")
	_sync_achievements()
	return SmaQuant.factor_research(exchange, factor, lookback)


func quant_regression(lookback: int, horizon: int) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var result := SmaQuant.factor_regression(exchange, lookback, horizon)
	if bool(result.get("ok", false)):
		SmaAcademy.record_milestone(academy, "quant")
		_push_side_comment("note_quant", "story.char.chen_xi.name", "note.quantOverfit")
		_sync_achievements()
	return result


func quant_ml(config: Dictionary) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var normalized := SmaQuant.normalize_config(config)
	var result := SmaQuant.ml_stock_selection(exchange, int(normalized["mlLookback"]),
		int(normalized["mlHorizon"]), int(normalized["mlTopN"]),
		int(normalized["mlTestPct"]), String(normalized["mlModel"]),
		bool(normalized["mlAutoTune"]))
	if bool(result.get("ok", false)):
		SmaAcademy.record_milestone(academy, "quant")
		_push_side_comment("note_quant", "story.char.chen_xi.name", "note.quantOverfit")
		_sync_achievements()
	return result


func set_quant_config(config: Dictionary) -> void:
	quant = SmaQuant.normalize_config(config)


func career_context() -> Dictionary:
	if exchange == null:
		return {"academy": academy}
	var account: Dictionary = exchange.state["account"]
	var tickers: Array = SmaCompanyCatalog.load_companies().keys()
	return {
		"academy": academy,
		"day": int(exchange.state["dayIndex"]),
		"equity": exchange.equity(),
		"initialCash": float(account.get("initialCash", START_CASH)),
		"careerIncome": float(account.get("careerIncome", 0.0)) + float(wallet["lifetimeEarned"]),
		"operatingWallet": not sandbox_mode,
		"trades": account.get("trades", []).size(),
		"optionTrades": account.get("optionTrades", []).size(),
		"futuresTrades": account.get("futuresTrades", []).size(),
		"equityHistory": account.get("equityHistory", []),
		"cashAdjustments": account.get("adjustments", []),
		"challengesCompleted": challenges.get("completed", []),
		"tickers": tickers,
	}


func career_progress() -> Dictionary:
	return SmaCareer.progress(career, career_context())


func _practical_career_enabled() -> bool:
	return started and exchange != null and not sandbox_mode and not daily_sprint_active \
		and not opening_gap_active and not black_friday_active and not scenario_drill_active


func career_practical_tasks() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if not _practical_career_enabled():
		return rows
	var targets := {}
	if academy_is_tool_unlocked("options.trade"):
		var stocks: Array = exchange.state["account"]["positions"].keys()
		stocks.sort()
		for ticker: String in stocks:
			if _has_protective_underlying(ticker) and not market_lock_info(ticker).get("locked", false):
				targets["hedge_protective_put"] = {"page": "options", "ticker": ticker}
				break
		if not targets.has("hedge_protective_put"):
			targets["hedge_protective_put"] = {"hint": "career.practical.holdStock"}
	var active_fund := is_fund_active()
	if active_fund or multiasset_unlocked():
		var regime := String(exchange.macro_world()["regime"])
		if regime in ["inflation", "slowdown"]:
			targets["macro_safe_haven"] = {"page": "fund" if active_fund else "multiasset",
				"assetId": "gold" if regime == "inflation" else "gov10"}
		else:
			targets["macro_safe_haven"] = {"hint": "career.practical.waitForCycle"}
	if active_fund:
		targets["beta_control_drill"] = {"page": "fund"}
	elif _personal_hedge_unlocked():
		targets["beta_control_drill"] = {"page": "trade", "ticker": SmaHedgeOps.HEDGE_TICKER}
	var records: Dictionary = career.get("practicalTasks", {})
	for id: String in SmaCareer.PRACTICAL_TASKS:
		if not targets.has(id) and not records.has(id):
			continue
		var row: Dictionary = SmaCareer.PRACTICAL_TASKS[id].duplicate()
		row["id"] = id
		row["target"] = targets.get(id, {})
		row["status"] = "available"
		if records.has(id):
			row["status"] = "claimed" if records[id].has("claimedDay") else "completed"
		rows.append(row)
	return rows


func claim_career_practical_task(task_id: String) -> Dictionary:
	if not _practical_career_enabled():
		return {"ok": false, "error": "career.practical.errorClaim"}
	var rewards := SmaCareer.claim_practical_task(career, task_id, get_day())
	if rewards.is_empty():
		return {"ok": false, "error": "career.practical.errorClaim"}
	SmaWallet.credit(wallet, float(rewards["rewardCash"]), "practical_task", get_day())
	var xp := SmaAcademy.award_xp(academy, "career:practical:" + task_id, int(rewards["rewardXp"]))
	SmaMindset.award_discipline(SmaMindset.ensure_state(career), get_day(), int(rewards["discipline"]))
	save_game(false)
	academy_changed.emit()
	state_changed.emit("career")
	toast_requested.emit(I18n.t("career.practical.claimedToast", {
		"cash": SmaFormat.money(float(rewards["rewardCash"])), "xp": xp, "points": rewards["discipline"],
	}))
	return {"ok": true, "xp": xp, "cash": rewards["rewardCash"], "discipline": rewards["discipline"]}


func _record_practical_trade(task_id: String, facts: Dictionary) -> bool:
	if not _practical_career_enabled() or not SmaCareer.record_practical_trade(career, task_id, facts, get_day()):
		return false
	toast_requested.emit(I18n.t("career.practical.readyToast", {
		"task": I18n.t("career.practical.%s.title" % task_id),
	}))
	return true


func _has_protective_underlying(ticker: String) -> bool:
	var stock: Dictionary = exchange.state["companies"].get(ticker, {})
	return not stock.is_empty() and not SmaEtfs.is_etf(ticker) \
		and not bool(stock.get("delisted", false)) and get_position_qty(ticker) > 0


func _record_protective_put(trade: Dictionary) -> void:
	var ticker := String(trade.get("ticker", ""))
	if trade.get("optionType") != "put" or not _has_protective_underlying(ticker):
		return
	career.quests.facts.protected = true
	var facts := trade.duplicate()
	facts["holdingQty"] = get_position_qty(ticker)
	_record_practical_trade("hedge_protective_put", facts)


func _record_safe_haven(asset_id: String, notional: float) -> void:
	career.quests.facts.crossAsset = true
	if asset_id in ["gov10","gold"]:
		career.quests.facts.protected = true
	if asset_id in ["gov10", "gold"] and notional >= SmaCareer.SAFE_HAVEN_NOTIONAL:
		_record_practical_trade("macro_safe_haven", {"assetId": asset_id,
			"notional": notional, "regime": exchange.macro_world()["regime"]})


func _personal_hedge_unlocked() -> bool:
	return academy_is_tool_unlocked("trade.short") \
		and not market_lock_info(SmaHedgeOps.HEDGE_TICKER).get("locked", false)


func _record_personal_mkt_hedges(fills: Array) -> void:
	if fills.is_empty() or not _practical_career_enabled() or not _personal_hedge_unlocked() \
			or career.get("practicalTasks", {}).has("beta_control_drill"):
		return
	var evaluated := {}
	var account: Dictionary = exchange.state["account"]
	for fill: Dictionary in fills:
		if fill.get("ticker") != SmaHedgeOps.HEDGE_TICKER or fill.get("action") not in ["openShort", "closeShort"]:
			continue
		var id := String(fill.get("orderId", ""))
		if id.is_empty() or evaluated.has(id):
			continue
		evaluated[id] = true
		if account["margin"]["forcedLiquidations"].any(func(entry): return entry.get("orderId") == id):
			continue
		var order := exchange._find_order(id)
		var qty := int(order.get("filledQty", 0))
		if qty <= 0:
			continue
		# Reverse this order's fills at the current marks. Other orders that
		# happened on the same clock tick stay in both valuations.
		var direction := -1.0 if fill["action"] == "openShort" else 1.0
		var value := direction * qty * float(exchange.quote(SmaHedgeOps.HEDGE_TICKER)["last"])
		var cash_change := -direction * qty * float(order["avgPrice"])
		for trade: Dictionary in account["trades"]:
			if trade.get("orderId") == id:
				cash_change -= float(trade["fee"])
		var nav := exchange.equity()
		var nav_before := nav - value - cash_change
		if nav <= 0.0 or nav_before <= 0.0:
			continue
		var beta_dollars := SmaHedgeOps.personal_dollar_beta(exchange.state, SmaCompanyCatalog.load_companies())
		var reduction := absf((beta_dollars - value) / nav_before) - absf(beta_dollars / nav)
		if _record_practical_trade("beta_control_drill", {"betaReduction": reduction}):
			return


func trading_return_pct() -> float:
	if exchange == null:
		return 0.0
	var initial := float(exchange.state["account"].get("initialCash", START_CASH))
	var capital := float(career["riskReview"]["capital"])
	return 100.0 * (get_equity() - capital - initial) / maxf(1.0, initial)


func promote_career() -> Dictionary:
	var result := SmaCareer.promote(career, career_context(),
		int(exchange.state["dayIndex"]) if exchange != null else 0)
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "career.errorNotReady"))
		order_rejected.emit(last_error)
		return result
	var rank: Dictionary = result.get("rank", {})
	wallet["monthlyRent"] = SmaWallet.rent_for_rank(int(rank["number"]))
	toast_requested.emit(I18n.t("toast.careerPromoted", {
		"rank": I18n.t(String(rank.get("titleKey", ""))),
		"xp": int(result.get("xp", 0)),
	}))
	for certificate in result.get("certificates", []):
		toast_requested.emit(I18n.t("toast.certificateEarned", {
			"names": I18n.t(String(certificate.get("id", ""))),
		}))
	save_game(false)
	career_promoted.emit(int(career.get("rank", 0)))
	if narrative != null:
		narrative.handle_event("career_promoted", {"rank": int(career.get("rank", 0))})
	_sync_achievements()
	state_changed.emit("career")
	return result


func accept_research_task(task_id: String) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var result := SmaCareer.accept_task(career, task_id,
		int(exchange.state["dayIndex"]))
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "career.task.errorUnavailable"))
		order_rejected.emit(last_error)
		return result
	save_game(false)
	state_changed.emit("career")
	return result


func career_report_context(task_id: String) -> Dictionary:
	if exchange == null:
		return {}
	var task: Dictionary = {}
	for entry in career.get("tasks", []):
		if String(entry.get("id", "")) == task_id:
			task = entry
			break
	if task.is_empty():
		return {}
	var ticker := String(task.get("ticker", ""))
	var quote: Dictionary = exchange.quote(ticker)
	var candles: Array = exchange.get_candles(ticker, "1D")
	return {
		"ticker": ticker,
		"last": float(quote.get("last", 0.0)),
		"trend": SmaCareer.trend_for(candles),
	}


func submit_investment_report(input: Dictionary) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var task_id := String(input.get("taskId", ""))
	var context_data := career_report_context(task_id)
	if context_data.is_empty():
		return {"ok": false, "error": "career.report.errorTask"}
	var ticker := String(context_data["ticker"])
	context_data["inspected"] = academy.get("inspectedTickers", []).has(ticker)
	context_data["financialsDone"] = SmaAcademy.is_unit_complete(academy, "u12")
	context_data["academy"] = academy
	var result := SmaCareer.submit_report(career, input, context_data,
		int(exchange.state["dayIndex"]))
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "career.report.errorTask"))
		order_rejected.emit(last_error)
		return result
	var cash := float(result.get("cash", 0.0))
	if cash > 0.0:
		SmaWallet.credit(wallet, cash * (1.0 + float(office_perks()["researchBonusPct"]) / 100.0),
			"research", get_day())
	var rep_bonds := SmaDeskBonds.ensure_state(career)
	SmaDeskBonds.add_affinity(rep_bonds, "chen_xi", 7)
	SmaDeskBonds.add_affinity(rep_bonds, "lao_chen", 5)
	_sync_office_financial_perks()
	toast_requested.emit(I18n.t("toast.reportGraded", {
		"score": int(result["report"]["score"]),
		"grade": String(result["report"]["grade"]),
		"xp": int(result.get("xp", 0)),
	}))
	save_game(false)
	academy_sync_practice()
	state_changed.emit("career")
	return result


func _advance_career() -> void:
	if exchange == null or sandbox_mode:
		return
	var day := int(exchange.state["dayIndex"])
	var ctx := career_context()
	var salary := SmaCareer.salary_due(career, day)
	if bool(salary.get("paid", false)):
		SmaWallet.credit(wallet, float(salary["amount"]), "salary", day)
		_add_session_update("recap.salary", {"amount": SmaFormat.money(float(salary["amount"]))})
	var rent_due := SmaWallet.settle_rent(wallet, get_career_rank(), day)
	if rent_due > 0 and float(wallet["debt"]) > 0.0:
		toast_requested.emit(I18n.t("wallet.overdue"))
	var evaluation := SmaCareer.evaluate(career, ctx, day)
	if bool(evaluation.get("due", false)):
		_mark_jump_event("careerReview")
		var record: Dictionary = evaluation["evaluation"]
		var grade := String(record["grade"])
		var bonus := SmaCareer.apply_review_consequences(career, grade, day)
		SmaWallet.credit(wallet, bonus, "bonus", day)
		var alpha_bonus := float(record.get("alphaBonus", 0.0))
		if alpha_bonus > 0.0:
			SmaWallet.credit(wallet, alpha_bonus, "alpha_bonus", day)
			_add_session_update("recap.alphaBonus", {"amount": SmaFormat.money(alpha_bonus),
				"alpha": SmaFormat.pct(float(record["alphaPct"]), 2)})
		_sync_career_margin_limit()
		if String(career["riskReview"]["status"]) == "pending":
			paused = true
			toast_requested.emit(I18n.t("wallet.reviewPending"))
		elif String(career["riskReview"]["status"]) == "watch":
			toast_requested.emit(I18n.t("wallet.reviewWatch"))
		toast_requested.emit(I18n.t("toast.careerEvaluation", {
			"grade": String(record["grade"]), "score": int(record["score"]),
		}))
		if grade in ["S", "A"]:
			push_headline("headline.kicker.review", "headline.reviewHonor.title",
				"headline.reviewHonor.body", "milestone",
				"%s · +%s" % [grade, SmaFormat.money(bonus)], "career", {
					"grade": grade, "score": int(record["score"]),
					"bonus": SmaFormat.money(bonus),
				})
		elif grade in ["D", "F"]:
			push_headline("headline.kicker.alert", "headline.reviewWarn.title",
				"headline.reviewWarn.body", "crisis",
				"%s (%d)" % [grade, int(record["score"])], "career", {
					"grade": grade, "score": int(record["score"]),
				})
	SmaCareer.refresh_tasks(career, day, ctx.get("tickers", []))
	var synced := SmaCareer.sync_certificates(career, ctx, day)
	for certificate in synced.get("newlyEarned", []):
		toast_requested.emit(I18n.t("toast.certificateEarned", {
			"names": String(certificate.get("id", "")),
		}))
	if rent_due > 0 or bool(salary.get("paid", false)) or bool(evaluation.get("due", false)) \
			or not synced.get("newlyEarned", []).is_empty():
		state_changed.emit("career")


func is_career_suspended() -> bool:
	return not sandbox_mode and String(career.get("riskReview", {}).get("status", "normal")) in ["pending", "retired"]


func _check_career_recovery(day: int) -> void:
	if not has_opening_desk() or day < 2:
		return
	var starting_cash := float(exchange.state["account"].get("initialCash", START_CASH))
	if get_equity() >= starting_cash * 0.58 or not SmaCareer.request_restructure(career):
		return
	paused = true
	_mark_jump_event("careerReview")
	_sync_career_margin_limit()
	if not _settling_session:
		save_game(false)
	toast_requested.emit(I18n.t("wallet.reviewPending"))
	state_changed.emit("career")


func _sync_career_margin_limit() -> void:
	if exchange == null:
		return
	var review: Dictionary = career["riskReview"]
	exchange.state["observedUntilDay"] = int(review["untilDay"]) if review["status"] == "watch" else 0


func resolve_career_review(retire: bool) -> bool:
	if exchange == null or not SmaCareer.resolve_restructure(career, retire, get_day(),
			SmaFund.RANK_REQUIREMENT if is_fund_active() else 1):
		return false
	wallet["monthlyRent"] = SmaWallet.rent_for_rank(get_career_rank())
	if not retire:
		career["lastEvalDay"] = get_day()
		var target := float(exchange.state["account"].get("initialCash", START_CASH)) * 0.65
		var capital := SmaFormat.round_to(maxf(0.0, maxf(target - get_equity(), -get_cash())), 2)
		if capital > 0.0:
			career["riskReview"]["capital"] = float(career["riskReview"]["capital"]) + capital
			exchange.apply_cash_adjustment(capital, "career_restart_capital")
	_sync_career_margin_limit()
	save_game(false)
	state_changed.emit("career")
	return true


func fund_unlocked() -> bool:
	return SmaFund.unlocked(career)


func fund_quotes() -> Dictionary:
	return {} if exchange == null else SmaFund.listed_quotes(exchange)


func fund_macro_hedge_quotes() -> Dictionary:
	return {} if exchange == null else SmaFund.macro_hedge_quotes(exchange.state, get_day())


func fund_buy_macro_hedge(asset_id: String, qty: int) -> Dictionary:
	return _fund_trade_macro_hedge(asset_id, qty, true)


func fund_sell_macro_hedge(asset_id: String, qty: int) -> Dictionary:
	return _fund_trade_macro_hedge(asset_id, qty, false)


func _fund_trade_macro_hedge(asset_id: String, qty: int, buying: bool) -> Dictionary:
	if exchange == null:
		return _reject_order("game.notStarted")
	if is_career_suspended():
		return _reject_order("wallet.reviewTradingBlocked")
	if is_story_paused() or is_fast_forwarding():
		return _reject_order("fund.macroHedge.errorPaused")
	var result := SmaFund.buy_macro_hedge(fund, exchange.state, asset_id, qty, get_day()) if buying \
		else SmaFund.sell_macro_hedge(fund, exchange.state, asset_id, qty, get_day())
	if not bool(result["ok"]):
		return _reject_order(String(result["error"]))
	if buying:
		_record_safe_haven(asset_id, float(result["notional"]))
	var quote: Dictionary = fund_macro_hedge_quotes()[asset_id]
	toast_requested.emit(I18n.t("fund.macroHedge.bought" if buying else "fund.macroHedge.sold", {
		"asset": I18n.t(quote["nameKey"]), "qty": qty, "amount": SmaFormat.money(float(result["notional"])),
	}))
	save_game(false)
	state_changed.emit("fund")
	return result


func fund_metrics() -> Dictionary:
	if exchange == null:
		return {}
	return SmaFund.metrics(fund, fund_quotes(), exchange.market_index(),
		float(exchange.quote("MKT").get("last", 0.0)), int(exchange.state["dayIndex"]))


func fund_strategy_status() -> Dictionary:
	if exchange == null or String(fund.get("status", "none")) != "active":
		return {}
	var quotes := fund_quotes()
	var m := SmaFund.metrics(fund, quotes, exchange.market_index(),
		float(exchange.quote("MKT").get("last", 0.0)), int(exchange.state["dayIndex"]))
	return SmaFund.strategy_status(fund, quotes, exchange.state, m, get_day())


func fund_leaderboard() -> Array:
	return SmaFund.leaderboard(fund, get_day(), exchange.state if exchange != null else {})


func fund_attribution() -> Dictionary:
	if exchange == null:
		return {}
	return SmaFund.attribution(fund, exchange)


func fund_risk_model() -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "fund.riskModel.history"}
	return SmaFund.factor_risk(fund, exchange, 60)


func create_fund(input: Dictionary) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	if not fund_unlocked():
		return {"ok": false, "error": "fund.errorLocked"}
	if String(fund.get("status", "none")) == "active":
		return {"ok": false, "error": "fund.errorAlreadyActive"}
	if has_modifier("zero_leverage") and input.get("leverageEnabled",false):
		return {"ok":false,"error":"order.err.zeroLeverage"}
	var benchmark_id := String(input.get("benchmarkId", "index"))
	var benchmark_start := 0.0
	if benchmark_id == "index":
		benchmark_start = exchange.market_index()
	elif benchmark_id == "mkt":
		benchmark_start = float(exchange.quote("MKT").get("last", 0.0))
	var result := SmaFund.setup(String(input.get("name", "")),
		String(input.get("strategy", "longOnly")), String(input.get("riskProfile", "balanced")),
		float(input.get("initialAum", SmaFund.AUM_OPTIONS[1])),
		float(input.get("managementRate", 0.02)), float(input.get("performanceRate", 0.2)),
		benchmark_id, float(input.get("hurdleRate", 0.0)),
		bool(input.get("leverageEnabled", false)), String(input.get("taxProfileId", "none")),
		int(exchange.state["dayIndex"]), String(exchange.state["seed"]), benchmark_start,
		SmaAcademy.has_license(academy, "steward"), float(office_perks()["clientTrustBonus"]))
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "fund.errorName"))
		order_rejected.emit(last_error)
		return result
	var first_launch := not bool(career.get("fundLaunched", false)) and float(fund.get("initialAum",0)) == 0.0
	SmaFund.transfer_studio_team(fund, result["fund"])
	fund = result["fund"]
	_apply_run_rules()
	SmaFund.initialize_peer_window(fund, exchange.state)
	_sync_office_financial_perks()
	var grad := SmaMandate.close_for_fund(mandate, fund_quotes(), int(exchange.state["dayIndex"]))
	if bool(grad.get("graduated", false)):
		var grad_payout := float(grad.get("payout", 0.0))
		SmaWallet.credit(wallet, grad_payout, "mandate", get_day())
		toast_requested.emit(I18n.t("mandate.toastGraduated", {
			"payout": SmaFormat.money(grad_payout),
		}))
	if narrative != null:
		narrative.set_flag("had_fund", true)
	if first_launch:
		career.fundLaunched = true
		fund_launched.emit({"name": fund.name, "initialAum": fund.initialAum, "anchor": fund_client_name(fund.clients[0])})
	toast_requested.emit(I18n.t("toast.fundCreated", {"name": String(fund["name"])}))
	push_headline("headline.kicker.fund", "headline.fundLaunch.title",
		"headline.fundLaunch.body", "milestone",
		SmaFormat.compact(float(fund.get("initialAum", 0.0))), "fund", {
			"name": String(fund["name"]),
			"aum": SmaFormat.compact(float(fund.get("initialAum", 0.0))),
		})
	_push_side_comment("note_fund", "story.char.su_he.name", "note.fundFiduciary")
	save_game(false)
	_sync_achievements()
	state_changed.emit("fund")
	if narrative != null:
		_bridge_stories()
		narrative.handle_event("fund_created", {"name": String(fund["name"])})
	return {"ok": true, "fund": fund}


func fund_buy(ticker: String, qty: int) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	if is_career_suspended():
		return _reject_order("wallet.reviewTradingBlocked")
	var result := SmaFund.buy(fund, fund_quotes(), ticker, qty,
		int(exchange.state["dayIndex"]))
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "fund.errorNotActive"))
		order_rejected.emit(last_error)
		return result
	_institutional_fill("fund",fund.account.trades.back(),result.get("realized",0))
	save_game(false)
	state_changed.emit("fund")
	return result


func fund_sell(ticker: String, qty: int) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	if is_career_suspended():
		return _reject_order("wallet.reviewTradingBlocked")
	var result := SmaFund.sell(fund, fund_quotes(), ticker, qty,
		int(exchange.state["dayIndex"]))
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "fund.errorNotActive"))
		order_rejected.emit(last_error)
		return result
	_institutional_fill("fund",fund.account.trades.back(),result.get("realized",0))
	save_game(false)
	state_changed.emit("fund")
	return result


func fund_hire(role_id: String) -> Dictionary:
	var result := SmaFund.hire(fund, role_id) if is_fund_active() \
		else SmaFund.hire_studio(fund, wallet, role_id, get_career_rank(), get_day())
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "fund.errorUnknownRole"))
		order_rejected.emit(last_error)
		return result
	toast_requested.emit(I18n.t("toast.fundHired", {
		"role": I18n.t(String(result["role"]["nameKey"]))}))
	_sync_office_financial_perks()
	save_game(false)
	state_changed.emit("fund")
	return result


func fund_fire(role_id: String) -> Dictionary:
	var result := SmaFund.fire(fund, role_id)
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "fund.errorNoEmployee"))
		order_rejected.emit(last_error)
		return result
	toast_requested.emit(I18n.t("toast.fundFired"))
	_sync_office_financial_perks()
	_reconcile_quant_bots()
	save_game(false)
	state_changed.emit("fund")
	return result


func fund_accept_client(candidate_id: String) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var result := SmaFund.accept_client(fund, candidate_id, fund_metrics(),
		int(exchange.state["dayIndex"]))
	if not bool(result.get("ok", false)):
		return result
	toast_requested.emit(I18n.t("toast.fundClientJoined", {
		"name": fund_client_name(result["client"])}))
	save_game(false)
	state_changed.emit("fund")
	return result


func fund_client_name(record: Dictionary) -> String:
	var name_key := SmaFund.client_name_key(record)
	return I18n.t(name_key) if I18n.has_key(name_key) else String(record.get("name", ""))


func fund_settle_redemption(client_id: String) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var had_bear_redemptions := SmaStoryService.has_pending_bear_redemption(fund)
	var result := SmaFund.settle_redemption(fund, client_id, fund_metrics(),
		int(exchange.state["dayIndex"]))
	if not bool(result.get("ok", false)):
		return result
	if _milestone_career():
		narrative.observe_bear_wave(get_day(), fund, had_bear_redemptions)
	if not _offer_milestone_story():
		save_game(false)
	state_changed.emit("fund")
	return result


func fund_withdraw_company_cash() -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var result := SmaFund.take_company_profit(fund)
	if not bool(result.get("ok", false)):
		return result
	SmaWallet.credit(wallet, float(result["amount"]), "fund", get_day())
	toast_requested.emit(I18n.t("toast.fundCashWithdrawn", {
		"amount": SmaFormat.money(float(result["amount"]))}))
	save_game(false)
	state_changed.emit("fund")
	return result


func fund_set_strategy(config: Dictionary) -> void:
	fund["quantPlan"] = SmaFund._normalize_plan(config)
	save_game(false)
	state_changed.emit("fund")


func fund_generate_plan() -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var result := SmaFund.build_plan(fund, exchange, int(exchange.state["dayIndex"]),
		fund.get("quantPlan", {}))
	if bool(result.get("ok", false)):
		fund["quantPlan"]["plan"] = result["plan"]
		fund["quantPlan"]["lastPlanDay"] = int(exchange.state["dayIndex"])
		save_game(false)
		state_changed.emit("fund")
	return result


func fund_apply_plan() -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var plan: Dictionary = fund.get("quantPlan", {}).get("plan", {})
	var result := SmaFund.apply_plan(fund, exchange, plan, int(exchange.state["dayIndex"]))
	if bool(result.get("ok", false)):
		fund["quantPlan"]["plan"] = null
		toast_requested.emit(I18n.t("toast.fundPlanApplied", {
			"applied": int(result.get("applied", 0)),
			"failed": result.get("failures", []).size(),
		}))
		save_game(false)
		state_changed.emit("fund")
	return result


func fund_research() -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	return SmaFund.research_plan(fund, exchange, fund.get("quantPlan", {}), 70, "sharpe")


func fund_apply_research(config: Dictionary) -> void:
	var plan: Dictionary = fund.get("quantPlan", {})
	plan["topN"] = int(config.get("topN", plan.get("topN", 5)))
	plan["cashBuffer"] = float(config.get("cashBuffer", plan.get("cashBuffer", 0.1)))
	plan["rebalanceDays"] = int(config.get("rebalanceDays",
		plan.get("rebalanceDays", 21)))
	plan["plan"] = null
	fund["quantPlan"] = SmaFund._normalize_plan(plan)
	toast_requested.emit(I18n.t("toast.fundResearchApplied"))
	save_game(false)
	state_changed.emit("fund")


func fund_optimize(method: String, lookback: int, max_weight: float,
		cash_buffer: float) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	return SmaFund.optimize_portfolio(exchange, method, lookback, max_weight, cash_buffer)


func fund_apply_optimizer(weights: Array) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var plan := SmaFund.optimizer_plan(fund, exchange, weights,
		int(exchange.state["dayIndex"]))
	if not bool(plan.get("ok", false)):
		return plan
	var result := SmaFund.apply_plan(fund, exchange, plan["plan"],
		int(exchange.state["dayIndex"]))
	toast_requested.emit(I18n.t("toast.fundOptimizerPlan", {
		"count": plan["plan"]["trades"].size()}))
	save_game(false)
	state_changed.emit("fund")
	return result


func _advance_fund() -> void:
	if exchange == null or String(fund.get("status", "none")) != "active":
		return
	var day := int(exchange.state["dayIndex"])
	_sync_office_financial_perks()
	var previous_fee_day := int(fund.get("lastFeeDay", 0))
	var previous_risk_days := int(fund.get("riskBreachDays", 0))
	var had_bear_redemptions := SmaStoryService.has_pending_bear_redemption(fund)
	var old_peak := float(fund.get("peakAum",fund.initialAum))
	var result := SmaFund.advance_day(fund, exchange, day)
	if fund.status=="active" and fund.peakAum>old_peak:
		institutional_honor.emit("honor.aum")
	SmaFund.settle_peer_window(fund, day, exchange.state)
	if int(fund.get("lastFeeDay", 0)) > previous_fee_day:
		_mark_jump_event("fundMonth")
	if int(fund.get("riskBreachDays", 0)) > previous_risk_days:
		_mark_jump_event("fundWarning")
	var events: Array = result.get("events", [])
	if _milestone_career():
		narrative.observe_bear_wave(day, fund, had_bear_redemptions, events)
	for event in events:
		var event_type := String(event.get("type", ""))
		if event_type == "redemptionRequest":
			_mark_jump_event("fundRedemption")
			if String(event.get("reason", "")) != "bearMarket":
				toast_requested.emit(I18n.t("toast.fundRedemptionRequest", {
					"name": fund_client_name(event)}))
			if narrative != null:
				narrative.handle_event("redemption_requested", event)
		elif event_type == "bearRedemptionWave":
			_mark_jump_event("fundRedemption")
			push_headline("headline.kicker.alert",
				"headline.fundBearWave.title",
				"headline.fundBearWave.body",
				"crisis",
				SmaFormat.pct(float(event.get("marketDrop", 0.0)), 1),
				"fund",
				{
					"drop": SmaFormat.pct(float(event.get("marketDrop", 0.0)), 1),
					"count": int(event.get("count", 1)),
				},
				"crisis_alarm")
		elif event_type == "bearWaveShielded":
			toast_requested.emit(I18n.t("toast.fundBearShielded", {
				"drop": SmaFormat.pct(float(event.get("marketDrop", 0.0)), 1)}))
		elif event_type == "closed":
			toast_requested.emit(I18n.t("toast.fundClosed", {
				"reason": I18n.t("fund.closeReason.%s" % String(event.get("reason", "")))}))
	var m := fund_metrics()
	if float(m.get("drawdown", 0.0)) >= 15.0 and narrative != null:
		narrative.handle_event("drawdown_breached", {"drawdown": float(m.get("drawdown", 0.0))})
	var auto := SmaFund.auto_rebalance(fund, exchange, day)
	if bool(auto.get("executed", false)):
		_add_session_update("toast.fundAutoRebalance", {
			"applied": int(auto.get("applied", 0)), "failed": 0})
	var br_changed := false
	if not sandbox_mode and not daily_sprint_active and String(fund.get("status", "none")) == "active":
		var event_seed := String(exchange.state.get("seed", DEFAULT_SEED))
		var br_res := SmaFundEvents.advance_day(fund, day, event_seed, _last_interactive_spawn_day != day)
		var spawned: Dictionary = br_res.get("spawned", {})
		if not spawned.is_empty():
			_last_interactive_spawn_day = day
			br_changed = true
			var eid := String(spawned["id"])
			push_headline("headline.kicker.boardroom",
				"fund.boardroom.%s.title" % eid,
				"fund.boardroom.%s.body" % eid,
				String(spawned.get("tone", "milestone")),
				I18n.t("fund.boardroom.windowBadge", {"days": SmaFundEvents.WINDOW_DAYS}),
				"fund", {}, "fund_event_open")
		elif String(br_res.get("expired", "")) != "":
			br_changed = true
		var sp_tickers: Array = SmaCompanyCatalog.load_companies().keys()
		sp_tickers.sort()
		var sp_res := SmaHedgeOps.advance_day(fund, day, event_seed,
			sp_tickers, _last_interactive_spawn_day != day)
		var sp_spawned: Dictionary = sp_res.get("spawned", {})
		if not sp_spawned.is_empty():
			_last_interactive_spawn_day = day
			br_changed = true
			var seid := String(sp_spawned["id"])
			var stk := String(sp_spawned.get("ticker", "APLA"))
			push_headline("headline.kicker.hedge",
				"hedge.special.%s.title" % seid,
				"hedge.special.%s.body" % seid,
				String(sp_res.get("tone", "wave")),
				"%s · %s" % [stk, I18n.t("fund.boardroom.windowBadge", {"days": SmaHedgeOps.SPECIAL_WINDOW_DAYS})],
				"fund", {"ticker": stk}, "fund_event_open")
		elif String(sp_res.get("expired", "")) != "":
			br_changed = true
		var had_podium: bool = fund["awards"].any(SmaStoryService.is_podium_award)
		var award := SmaEndgame.evaluate_season_award(fund, wallet, fund_metrics(), fund_leaderboard(), day)
		if not award.is_empty():
			br_changed = true
			if int(award["trophyCount"]) > 0:
				season_award_earned.emit(award.duplicate(true))
				celebrate_day = day
			if _milestone_career():
				narrative.observe_season_award(day, had_podium, award)
			var award_xp := SmaOffice.scaled_xp(office, int(award.get("xp", 0)))
			if award_xp > 0:
				academy["xp"] = int(academy.get("xp", 0)) + award_xp
			var pbadge := String(award.get("primaryBadge", "season_review"))
			var award_params := {
				"season": int(award["season"]),
				"rank": int(award["rank"]),
				"total": int(award["totalPeers"]),
				"award": I18n.t("fund.award.badge.%s" % pbadge),
				"prize": SmaFormat.money(float(award["walletPrize"])),
				"ret": SmaFormat.pct(float(award["fundReturnPct"]), 2),
				"xp": award_xp,
			}
			toast_requested.emit(I18n.t("fund.award.toast", award_params))
			var title_k := "fund.award.headline.annualTitle" if bool(award.get("annual", false)) \
				else "fund.award.headline.title"
			push_headline("headline.kicker.awards", title_k, "fund.award.headline.body",
				String(award.get("tone", "milestone")),
				"#%d · +%s" % [int(award["rank"]), SmaFormat.money(float(award["walletPrize"]))],
				"fund", award_params, "award_fanfare")
			var aw_bonds := SmaDeskBonds.ensure_state(career)
			for bcid in SmaDeskBonds.character_ids():
				SmaDeskBonds.add_affinity(aw_bonds, bcid, 6)
			_sync_office_financial_perks()
			academy_changed.emit()
	if not events.is_empty() or bool(auto.get("executed", false)) or br_changed:
		state_changed.emit("fund")


func active_fund_event() -> Dictionary:
	if exchange == null or sandbox_mode or not is_fund_active():
		return {}
	return SmaFundEvents.active_event(fund)


func fund_event_cost(event_id: String, choice_id: String) -> float:
	return SmaFundEvents.effective_cost(event_id, choice_id, office_perks())


func resolve_fund_event(choice_id: String) -> Dictionary:
	if exchange == null or not is_fund_active():
		return {"ok": false, "error": "fund.errorNotActive"}
	var perks := office_perks()
	var metrics := fund_metrics()
	var mkt_ret := exchange.market_index_change()
	var res := SmaFundEvents.resolve(fund, wallet, choice_id, perks, metrics, get_day(), mkt_ret)
	if not bool(res.get("ok", false)):
		last_error = String(res.get("error", "fund.boardroom.errorChoice"))
		order_rejected.emit(last_error)
		return res
	var gained_xp := SmaOffice.scaled_xp(office, int(res.get("xp", 0)))
	if gained_xp > 0:
		academy["xp"] = int(academy.get("xp", 0)) + gained_xp
	res["xpGained"] = gained_xp
	var sound_key := String(res.get("sound", "fund_event_win"))
	var eid := String(res["eventId"])
	var badge := ""
	if float(res.get("aumAdded", 0.0)) > 0.0:
		badge = "AUM +" + SmaFormat.compact(float(res["aumAdded"]))
	elif float(res.get("walletDelta", 0.0)) > 0.0:
		badge = "+" + SmaFormat.money(float(res["walletDelta"]))
	elif float(res.get("trustDelta", 0.0)) != 0.0:
		var td := float(res["trustDelta"])
		badge = I18n.t("fund.clients.trust") + (" +%.0f" % td if td > 0.0 else " %.0f" % td)
	var outcome_params := {
		"aum": SmaFormat.compact(float(res.get("aumAdded", 0.0))),
		"wallet": SmaFormat.money(float(res.get("walletDelta", 0.0))),
		"company": SmaFormat.signed_money(float(res.get("companyCashDelta", 0.0))),
		"trust": "%+.0f" % float(res.get("trustDelta", 0.0)),
		"xp": gained_xp,
	}
	toast_requested.emit(I18n.t(String(res["outcomeKey"]), outcome_params))
	if String(res.get("tone", "wave")) in ["bull", "milestone"]:
		celebrate_day = get_day()
	var emit_headline := String(res.get("tone", "wave")) == "bull" or float(res.get("aumAdded", 0.0)) > 0.0
	if emit_headline:
		push_headline("headline.kicker.boardroom",
			"fund.boardroom.%s.title" % eid,
			String(res["outcomeKey"]),
			String(res["tone"]), badge, "fund", outcome_params, sound_key)
	elif not _fast_forward_active and sound_key != "":
		sound_requested.emit(sound_key)
	var br_bonds := SmaDeskBonds.ensure_state(career)
	SmaDeskBonds.add_affinity(br_bonds, "lin_lan", 5)
	SmaDeskBonds.add_affinity(br_bonds, "su_he", 4)
	_sync_office_financial_perks()
	save_game(false)
	academy_changed.emit()
	state_changed.emit("fund")
	return res


# ---------------------------------------------------------------------------
# Specialist Active Desk Skills & Character Bonds
# ---------------------------------------------------------------------------

func ready_staff_skills() -> Array[String]:
	if exchange == null or sandbox_mode:
		return []
	return SmaStaffSkills.ready_roles(fund, office_staff(), get_day(), _upgraded_staff_office())


func _upgraded_staff_office() -> bool:
	return SmaOffice.is_owned(office, "vip_lounge") or SmaOffice.is_owned(office, "skyline_penthouse")


func staff_action_quota() -> Dictionary:
	return SmaStaffSkills.action_quota(fund, office_staff(), get_day(), _upgraded_staff_office())


func staff_skill_cooldown(role_id: String) -> int:
	if exchange == null:
		return 0
	return SmaStaffSkills.cooldown_remaining(fund, role_id, get_day())


func staff_skill_intel(role_id: String) -> Dictionary:
	var st: Variant = fund.get("staffSkills", {})
	if typeof(st) != TYPE_DICTIONARY:
		return {}
	var map: Variant = (st as Dictionary).get("lastIntel", {})
	if typeof(map) != TYPE_DICTIONARY or not (map as Dictionary).has(role_id):
		return {}
	return ((map as Dictionary)[role_id] as Dictionary).duplicate(true)


func activate_staff_skill(role_id: String) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var locked: Array = []
	for raw_tk in exchange.state.get("companies", {}).keys():
		var tk := String(raw_tk)
		if bool(market_lock_info(tk).get("locked", false)):
			locked.append(tk)
	var res := SmaStaffSkills.activate(
		fund, wallet, mandate, office_staff(),
		exchange.state.get("companies", {}), role_id, get_day(),
		String(exchange.state.get("seed", DEFAULT_SEED)), locked, _upgraded_staff_office())
	if not bool(res.get("ok", false)):
		last_error = String(res.get("error", "staff.skill.errorUnknown"))
		order_rejected.emit(last_error)
		return res
	var gained_xp := SmaOffice.scaled_xp(office, int(res.get("xp", 0)))
	if gained_xp > 0:
		academy["xp"] = int(academy.get("xp", 0)) + gained_xp
	res["xpGained"] = gained_xp
	var sk_bonds := SmaDeskBonds.ensure_state(career)
	SmaDeskBonds.add_affinity(sk_bonds, "chen_xi", 3)
	SmaDeskBonds.add_affinity(sk_bonds, "su_he", 2)
	_sync_office_financial_perks()
	if not _fast_forward_active:
		sound_requested.emit("skill_cast")
	toast_requested.emit(I18n.t("staff.skill.toastActivated", {
		"role": I18n.t("fund.role.%s.name" % role_id),
		"skill": I18n.t("staff.skill.%s.title" % role_id),
		"xp": gained_xp,
	}))
	save_game(false)
	academy_changed.emit()
	state_changed.emit("fund")
	return res


func bond_context() -> Dictionary:
	var flags: Dictionary = narrative.flags if narrative != null else {}
	var seen: Dictionary = narrative.seen if narrative != null else {}
	return {
		"day": get_day(),
		"careerRank": get_career_rank(),
		"fundActive": is_fund_active(),
		"mandatesDone": completed_mandate_clients().size(),
		"reportsCount": (career.get("reports", []) as Array).size(),
		"sideQuests": career.quests.sideQuests,
		"guMarginSeen": bool(seen.get("rival_margin_call", false)) or flags.has(SmaRivals.MARGIN_DAY),
	}


func live_bond_context() -> Dictionary:
	var ctx := bond_context()
	if exchange == null:
		return ctx
	var snap := ending_snapshot()
	var growth := 0.0
	for row in exchange.position_rows():
		var firm:Dictionary = exchange.state.companies[row.ticker].company
		if firm.get("sector") == "technology" and float(firm.get("financials",{}).get("pe",0.0)) >= 25.0:
			growth += row.marketValue
	ctx.merge(career.quests.facts)
	ctx.merge({"hasTechOverweight":growth > maxf(0.0,snap.equity)*0.35,
		"shortWins":int(bool(ctx.get("shortWin",false))),"liveBots":snap.liveBots,
		"guMarginCalled":ctx.guMarginSeen,"drawdownPct":snap.maxDrawdownPct,
		"avgTrust":snap.avgTrust,"chapter":career.quests.currentChapter,
		"pathFlag":narrative.flags.get("path",""),"mindsetState":career.get("mindset",{}).get("state","")})
	return ctx


func desk_bond_rows() -> Array[Dictionary]:
	var bonds := SmaDeskBonds.ensure_state(career)
	var ctx := live_bond_context()
	var day := get_day() if exchange != null else 0
	var rows: Array[Dictionary] = []
	for spec in SmaDeskBonds.CHARACTERS:
		var cid := String(spec["id"])
		var pts := SmaDeskBonds.affinity(bonds, cid)
		var r := SmaDeskBonds.rank_for_points(pts)
		rows.append({
			"id": cid,
			"colorHex": String(spec["colorHex"]),
			"portrait": String(spec["portrait"]),
			"storyId": String(spec["storyId"]),
			"quoteKey": SmaDeskBonds.contextual_quote(cid, ctx, bonds.talkCount.get(cid,0)),
			"storyMinAffinity": int(spec["storyMinAffinity"]),
			"perkKey": String(spec["perkKey"]),
			"points": pts,
			"rank": r,
			"perkActive": r >= 3,
			"talkCooldown": SmaDeskBonds.talk_cooldown_remaining(bonds, cid, day),
			"storyUnlocked": SmaDeskBonds.can_launch_story(bonds, cid, ctx),
			"storyDone": SmaDeskBonds.is_story_completed(bonds, cid),
		})
	return rows


func talk_to_character(char_id: String) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var bonds := SmaDeskBonds.ensure_state(career)
	var res := SmaDeskBonds.talk(bonds, char_id, get_day())
	if not bool(res.get("ok", false)):
		last_error = String(res.get("error", "deskBond.errorUnknown"))
		order_rejected.emit(last_error)
		return res
	var gained_xp := SmaOffice.scaled_xp(office, int(res.get("xp", 0)))
	if gained_xp > 0:
		academy["xp"] = int(academy.get("xp", 0)) + gained_xp
	res["xpGained"] = gained_xp
	res.quoteKey = SmaDeskBonds.contextual_quote(char_id,live_bond_context(),bonds.talkCount[char_id]-1)
	_sync_office_financial_perks()
	if not _fast_forward_active:
		sound_requested.emit("bond_chime")
	toast_requested.emit(I18n.t("bond.talkToast", {
		"name": I18n.t("story.char.%s.name" % char_id),
		"gain": int(res["gain"]),
		"quote": I18n.t(String(res["quoteKey"])),
	}))
	if bool(res.get("rankedUp", false)):
		push_headline("headline.kicker.bond", "bond.rankUp.title", "bond.rankUp.body",
			"milestone", "Lv.%d" % int(res["rank"]), "story", {
				"name": I18n.t("story.char.%s.name" % char_id),
				"rank": int(res["rank"]),
				"rankTitle": I18n.t("bond.rank.%d" % int(res["rank"])),
			}, "bond_chime")
	save_game(false)
	academy_changed.emit()
	state_changed.emit("bonds")
	return res


func launch_bond_story(char_id: String) -> Dictionary:
	if exchange == null or narrative == null:
		return {"ok": false, "error": "game.notStarted"}
	if narrative.is_active():
		return {"ok": false, "error": "bond.errorStoryBusy"}
	var spec := SmaDeskBonds.character_def(char_id)
	if spec.is_empty():
		return {"ok": false, "error": "deskBond.errorUnknown"}
	var bonds := SmaDeskBonds.ensure_state(career)
	var done := SmaDeskBonds.is_story_completed(bonds, char_id)
	if not done and not SmaDeskBonds.can_launch_story(bonds, char_id, bond_context()):
		return {"ok": false, "error": "bond.errorStoryLocked"}
	var sid := String(spec["storyId"])
	var started_ok := narrative.start_replay(sid) if done else narrative.start_story(sid)
	return {"ok": started_ok, "storyId": sid, "replay": done}


func tax_estimate(config: Dictionary) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var input := config.duplicate(true)
	input["trades"] = exchange.state["account"].get("trades", [])
	input["dividends"] = exchange.state["account"].get("dividends", [])
	var uk_shares: Array = []
	if bool(input.get("ukShares", true)):
		for ticker in SmaCompanyCatalog.load_companies().keys():
			uk_shares.append(String(ticker))
	input["ukShareTickers"] = uk_shares
	var result := SmaTax.estimate(input)
	if bool(result.get("ok", false)):
		SmaAcademy.record_milestone(academy, "tax")
		_sync_achievements()
	return result


func challenge_progress() -> Dictionary:
	if exchange == null:
		return {}
	return SmaChallenges.progress(challenges, exchange)


func start_challenge(challenge_id: String) -> Dictionary:
	if not started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var result := SmaChallenges.start(challenges, academy, challenge_id,
		int(exchange.state["dayIndex"]), exchange.equity())
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "challenges.errorUnknown"))
		order_rejected.emit(last_error)
		return result
	save_game(false)
	state_changed.emit("challenge")
	return result


func abandon_challenge() -> Dictionary:
	if not started:
		return {"ok": false, "error": "game.notStarted"}
	var result := SmaChallenges.abandon(challenges)
	if not bool(result.get("ok", false)):
		return result
	save_game(false)
	state_changed.emit("challenge")
	return result


func _check_challenges() -> void:
	if exchange == null:
		return
	var result := SmaChallenges.check(challenges, academy, exchange)
	var status := String(result.get("status", ""))
	if status.is_empty():
		return
	if status == "completed":
		var definition: Dictionary = result.get("definition", {})
		toast_requested.emit(I18n.t("toast.challengeCompleted", {
			"challenge": I18n.t(String(definition.get("titleKey", ""))),
			"xp": int(result.get("xp", definition.get("xp", 0))),
		}))
		challenge_finished.emit(status, String(result.get("id", "")))
		_push_side_comment("note_challenge", "story.char.gu_yan.name", "note.challengeWin")
		_sync_achievements()
		state_changed.emit("challenge")
	elif status == "failed":
		var definition: Dictionary = result.get("definition", {})
		toast_requested.emit(I18n.t("toast.challengeFailed", {
			"challenge": I18n.t(String(definition.get("titleKey", ""))),
		}))
		challenge_finished.emit(status, String(result.get("id", "")))
		state_changed.emit("challenge")


func select_ticker(ticker: String) -> void:
	if exchange == null:
		return
	var symbol := ticker.to_upper()
	if exchange.state["companies"].has(symbol):
		selected_ticker = symbol
		if SmaAcademy.record_inspection(academy, symbol):
			academy_sync_practice()
		state_changed.emit("selection")


func chart_drawings_for(ticker: String) -> Dictionary:
	return chart_drawings.get(ticker, {})


func set_chart_drawings(ticker: String, lines: Array, trends: Array) -> void:
	if lines.is_empty() and trends.is_empty():
		chart_drawings.erase(ticker)
	else:
		chart_drawings[ticker] = {"hlines": lines.duplicate(), "trendlines": trends.duplicate(true)}
	save_game(false)


func chart_timeframe() -> String:
	var value := String(settings.get("chartTimeframe", "1m"))
	return value if SmaMinuteSeries.CHART_TIMEFRAMES.has(value) else "1m"


func set_chart_timeframe(value: String) -> void:
	if SmaMinuteSeries.CHART_TIMEFRAMES.has(value) and value != chart_timeframe():
		settings["chartTimeframe"] = value
		state_changed.emit("chart_timeframe")


# ---------------------------------------------------------------------------
# Watchlist and price alerts
# ---------------------------------------------------------------------------

func is_watched(ticker: String) -> bool:
	return SmaAlerts.is_watched(alerts, ticker)


func toggle_watch(ticker: String) -> bool:
	if exchange == null:
		return false
	var symbol := ticker.strip_edges().to_upper()
	if not exchange.state["companies"].has(symbol):
		return false
	var watched := SmaAlerts.toggle_watch(alerts, symbol)
	save_game(false)
	state_changed.emit("alerts")
	return watched


func add_to_watchlist(tickers: Array) -> int:
	if exchange == null:
		return 0
	var added := 0
	for ticker: String in tickers:
		if exchange.state["companies"].has(ticker) and not is_watched(ticker):
			if SmaAlerts.toggle_watch(alerts, ticker):
				added += 1
	if added > 0:
		save_game(false)
		state_changed.emit("alerts")
	return added


func watchlist() -> Array:
	return SmaAlerts.watchlist(alerts)


func cycle_trade_ticker(step: int) -> void:
	if exchange == null or step == 0:
		return
	var companies: Dictionary = exchange.state["companies"]
	var listed := func(ticker): return companies.has(ticker) and not companies[ticker].get("delisted", false)
	var candidates := watchlist().filter(listed)
	if candidates.is_empty():
		var account: Dictionary = exchange.state["account"]
		var held: Array = account["positions"].keys()
		for ticker: String in account["shorts"]:
			if not held.has(ticker):
				held.append(ticker)
		candidates = held.filter(listed)
		candidates.sort()
	if candidates.is_empty():
		candidates = companies.keys().filter(func(ticker):
			return listed.call(ticker) and not market_lock_info(ticker).get("locked", false))
		candidates.sort()
	if candidates.is_empty():
		return
	var index := candidates.find(selected_ticker)
	if index == -1:
		index = -1 if step > 0 else 0
	select_ticker(String(candidates[posmod(index + step, candidates.size())]))


func price_alerts() -> Array:
	return SmaAlerts.all(alerts)


func add_price_alert(ticker: String, side: String, price: float) -> Dictionary:
	if exchange == null:
		return {"ok": false, "alert": {}, "error": "alerts.invalidTicker"}
	var symbol := ticker.strip_edges().to_upper()
	var company: Dictionary = exchange.state["companies"].get(symbol, {})
	if company.is_empty():
		return {"ok": false, "alert": {}, "error": "alerts.invalidTicker"}
	var direction := side.strip_edges().to_lower()
	if not SmaAlerts.SIDES.has(direction):
		return {"ok": false, "alert": {}, "error": "alerts.invalidDirection"}
	var last := float(company.get("last", 0.0))
	if price <= 0.0 or not is_finite(price) or last <= 0.0:
		return {"ok": false, "alert": {}, "error": "alerts.invalidPrice"}
	if direction == "above" and price <= last:
		return {"ok": false, "alert": {}, "error": "alerts.aboveMustBeHigher"}
	if direction == "below" and price >= last:
		return {"ok": false, "alert": {}, "error": "alerts.belowMustBeLower"}
	var result := SmaAlerts.add_alert(alerts, symbol, direction, price,
		int(exchange.state["dayIndex"]))
	if bool(result.get("ok", false)):
		_push_side_comment("note_alert", "story.char.chen_xi.name", "note.priceAlert")
		save_game(false)
		state_changed.emit("alerts")
	return result


func remove_price_alert(alert_id: String) -> bool:
	var removed := SmaAlerts.remove_alert(alerts, alert_id)
	if removed:
		save_game(false)
		state_changed.emit("alerts")
	return removed


func clear_triggered_alerts() -> int:
	var removed := SmaAlerts.remove_triggered(alerts)
	if removed > 0:
		save_game(false)
		state_changed.emit("alerts")
	return removed


# ---------------------------------------------------------------------------
# Academy
# ---------------------------------------------------------------------------

func academy_snapshot() -> Dictionary:
	var account: Dictionary = exchange.state["account"] if exchange != null else {}
	return {
		"trades": account.get("trades", []),
		"orders": exchange.state["orders"] if exchange != null else [],
		"positions": account.get("positions", {}),
		"shorts": account.get("shorts", {}),
		"dividends": account.get("dividends", []),
		"margin": account.get("margin", {}),
		"bonds": account.get("bonds", []),
		"fx": account.get("fx", []),
		"commodities": account.get("commodities", []),
		"crypto": account.get("crypto", []),
		"optionTrades": account.get("optionTrades", []),
		"options": account.get("options", []),
		"futures": account.get("futures", []),
		"futuresTrades": account.get("futuresTrades", []),
		"realizedPnl": float(account.get("realizedPnl", 0.0)) \
			+ float(account.get("optionRealized", 0.0)) \
			+ float(account.get("futuresRealized", 0.0)),
		"cash": float(account.get("cash", 0.0)),
		"equity": exchange.equity() if exchange != null else 0.0,
		"etfTickers": exchange.state.get("etfTickers", []) if exchange != null else [],
		"careerRank": int(career.get("rank", 1)),
		"challengesCompleted": challenges.get("completed", []),
		"fundFounded": String(fund.get("status", "none")) != "none",
		"milestones": academy.get("milestones", {}),
		"day": get_day(),
	}


func _record_achievements(achievement_ids: Array) -> void:
	if achievement_ids.is_empty():
		return
	achievement_unlocked.emit(achievement_ids)
	for achievement_id in achievement_ids:
		toast_requested.emit(I18n.t("toast.achievement", {
			"name": I18n.t(SmaAcademy.achievement_title_key(String(achievement_id))),
		}))


func _sync_achievements() -> void:
	if academy.is_empty():
		return
	_record_achievements(SmaAcademy.evaluate_achievements(academy, academy_snapshot()))


func _award_unit_scholarship(unit_id: String) -> void:
	if exchange == null or academy.is_empty() or sandbox_mode or unit_id == "":
		return
	var milestones: Dictionary = academy.get("milestones", {})
	var key := "scholarship:%s" % unit_id
	if bool(milestones.get(key, false)):
		return
	milestones[key] = true
	academy["milestones"] = milestones
	SmaWallet.credit(wallet, SmaAcademy.SCHOLARSHIP_CASH, "scholarship", get_day())
	toast_requested.emit(I18n.t("toast.unitScholarship", {
		"amount": SmaFormat.money(SmaAcademy.SCHOLARSHIP_CASH),
	}))
	state_changed.emit("scholarship")


func academy_sync_practice() -> void:
	if exchange == null or academy.is_empty():
		return
	var snapshot := academy_snapshot()
	var completed := SmaAcademy.sync_practice(academy, snapshot, get_day())
	var achievements := SmaAcademy.evaluate_achievements(academy, snapshot)
	if completed.is_empty() and achievements.is_empty():
		return
	for entry in completed:
		if bool(entry.get("completed", false)):
			var done_id := String(entry.get("unitId", ""))
			toast_requested.emit(I18n.t("toast.unitComplete"))
			_award_unit_scholarship(done_id)
			if narrative != null:
				narrative.handle_event("unit_completed", {"unit_id": done_id})
	_record_achievements(achievements)
	academy_changed.emit()
	save_game(false)


func academy_mark_section_read(unit_id: String, section_id: String) -> Dictionary:
	var result := SmaAcademy.mark_section_read(academy, unit_id, section_id, get_day())
	if bool(result.get("ok", false)):
		var achievements := SmaAcademy.evaluate_achievements(academy, academy_snapshot())
		_record_achievements(achievements)
		academy_changed.emit()
		if bool(result.get("completed", false)):
			toast_requested.emit(I18n.t("toast.unitComplete"))
			_award_unit_scholarship(unit_id)
			if narrative != null:
				narrative.handle_event("unit_completed", {"unit_id": unit_id})
		save_game(false)
		result["achievements"] = achievements
	return result


func academy_submit_quiz(unit_id: String, session: Dictionary, answers: Dictionary) -> Dictionary:
	var grade := SmaAcademy.grade_quiz(session, answers)
	var record := SmaAcademy.record_quiz(academy, unit_id, int(grade["score"]), get_day())
	var achievements := SmaAcademy.evaluate_achievements(academy, academy_snapshot())
	_record_achievements(achievements)
	academy_changed.emit()
	if bool(record.get("completed", false)):
		toast_requested.emit(I18n.t("toast.unitComplete"))
		_award_unit_scholarship(unit_id)
		if narrative != null:
			narrative.handle_event("unit_completed", {"unit_id": unit_id})
	save_game(false)
	return {"grade": grade, "record": record, "achievements": achievements}


func academy_submit_license(id: String, answers: Dictionary) -> Dictionary:
	if not started or sandbox_mode:
		return {"grade": {}}
	var grade := SmaAcademy.submit_license_exam(academy, id, answers)
	if grade.get("passed", false):
		academy_changed.emit()
		save_game(false)
	return {"grade": grade}


func _sync_license_perks() -> void:
	if exchange == null or sandbox_mode:
		return
	exchange.state["licensedStocks"] = SmaAcademy.has_license(academy, "seat")
	exchange.state["licensedOptions"] = SmaAcademy.has_license(academy, "options")
	exchange.state["licensedBorrow"] = SmaAcademy.has_license(academy, "credit")
	if exchange.state["licensedStocks"] and not academy["milestones"].get("seatLicenseGrant", false):
		SmaWallet.credit(wallet, 500.0, "seatLicense", get_day())
		academy["milestones"]["seatLicenseGrant"] = true
	_sync_office_financial_perks()


func academy_submit_test_out(unit_id: String, session: Dictionary,
		answers: Dictionary) -> Dictionary:
	var grade := SmaAcademy.grade_quiz(session, answers)
	var passed := int(grade.get("score", 0)) >= SmaAcademy.TEST_OUT_SCORE
	grade["passed"] = passed
	var record := SmaAcademy.record_test_out(academy, unit_id, int(grade["score"]), get_day())
	var achievements := SmaAcademy.evaluate_achievements(academy, academy_snapshot())
	_record_achievements(achievements)
	academy_changed.emit()
	if bool(record.get("testedOut", false)):
		toast_requested.emit(I18n.t("academy.testOutPassedToast", {
			"unit": I18n.t(String(SmaAcademy.unit(unit_id).get("titleKey", unit_id))),
		}))
		_award_unit_scholarship(unit_id)
		if narrative != null:
			narrative.handle_event("unit_completed", {"unit_id": unit_id})
	save_game(false)
	return {"grade": grade, "record": record, "achievements": achievements}


func set_player_name(value: String) -> void:
	var clean := value.strip_edges().substr(0, 24)
	settings["playerName"] = clean
	if started and not sandbox_mode:
		save_game(false)
	state_changed.emit("settings")


func display_player_name() -> String:
	var saved := String(settings.get("playerName", "")).strip_edges()
	return saved if saved != "" else I18n.t("player.defaultName")


func _push_side_comment(note_id: String, speaker_key: String, text_key: String) -> void:
	if academy.is_empty() or sandbox_mode:
		return
	var milestones: Dictionary = academy.get("milestones", {})
	var notes: Array = milestones.get("notes", []) if milestones.get("notes") is Array else []
	for item in notes:
		if item is Dictionary and String(item.get("id", "")) == note_id:
			return
	notes.append({
		"id": note_id,
		"speakerKey": speaker_key,
		"textKey": text_key,
		"day": get_day(),
	})
	milestones["notes"] = notes
	academy["milestones"] = milestones
	toast_requested.emit("%s: %s" % [I18n.t(speaker_key), I18n.t(text_key)])


func side_comments() -> Array:
	var milestones: Dictionary = academy.get("milestones", {})
	var notes: Variant = milestones.get("notes", [])
	return notes if notes is Array else []


## Global objective tracker across all 4 acts, giving one clear next step
## plus optional active-challenge progress and path-tailored hint.
func current_objective() -> Dictionary:
	var opening_desk := has_opening_desk()
	var day := get_day()
	var path_flag := String(narrative.flags.get("path", "")) if narrative != null else ""
	var path_hint := ""
	if path_flag == "value":
		path_hint = I18n.t("objective.pathHint.value")
	elif path_flag == "momentum":
		path_hint = I18n.t("objective.pathHint.momentum")
	var challenge_info := challenge_progress() if exchange != null else {}
	if opening_desk and SmaBlackFriday.is_complete(black_friday):
		return {
			"act": 4, "actKey": "objective.act4",
			"title": I18n.t("desk.masteryTitle"),
			"detail": I18n.t("desk.masteryDetail"),
			"target": "fund", "button": I18n.t("objective.goFund"),
			"pathHint": path_hint, "challenge": challenge_info,
		}
	if opening_desk and (day < FIRST_MANDATE_DAY \
			or (day == FIRST_MANDATE_DAY and opening_mandate_available())):
		return _desk_objective()
	if not opening_desk and has_intro_task():
		var needs_first_fill: bool = intro["receipt"].is_empty()
		var intro_button := "objective.goTrade"
		if not needs_first_fill:
			intro_button = "intro.openReview" if intro["review"].is_empty() else "objective.goDashboard"
		return {
			"act": 1, "actKey": "objective.act1",
			"title": I18n.t("objective.intro.title"),
			"detail": I18n.t("objective.intro.detail"),
			"target": "trade" if needs_first_fill else "dashboard",
			"button": I18n.t(intro_button),
			"pathHint": path_hint, "challenge": challenge_info,
		}
	if not opening_desk and opening_gap_unlocked() and not SmaOpeningGap.is_complete(opening_gap):
		return {
			"act": 1, "actKey": "objective.act1",
			"title": I18n.t("objective.gap.title"),
			"detail": I18n.t("objective.gap.detail"),
			"target": "opening_gap",
			"button": I18n.t("gap.start" if opening_gap.is_empty() else "gap.resume"),
			"pathHint": path_hint, "challenge": challenge_info,
		}
	if not opening_desk and not is_unit_complete("u4"):
		return {
			"act": 1, "actKey": "objective.act1",
			"title": I18n.t("objective.core.title"),
			"detail": I18n.t("objective.core.detail"),
			"target": "academy",
			"button": I18n.t("objective.goAcademy"),
			"pathHint": path_hint, "challenge": challenge_info,
		}
	if not fund_unlocked() and not is_fund_active():
		if is_mandate_active():
			var mm := mandate_metrics()
			return {
				"act": 2, "actKey": "objective.act2",
				"title": I18n.t("mandate.objectiveTitle"),
				"detail": I18n.t("mandate.objectiveDetail", {
					"days": int(mm.get("daysLeft", 0)),
					"drawdown": SmaFormat.pct_plain(mm.maxDrawdownLimitPct, 0),
				}),
				"target": "fund", "button": I18n.t("mandate.openDesk"),
				"pathHint": path_hint, "challenge": challenge_info,
			}
		if opening_desk:
			return {
				"act": 2, "actKey": "objective.act2",
				"title": I18n.t("desk.careerTitle"),
				"detail": I18n.t("desk.careerDetail"),
				"target": "career", "button": I18n.t("nav.career"),
				"pathHint": path_hint, "challenge": challenge_info,
			}
		return {
			"act": 2, "actKey": "objective.act2",
			"title": I18n.t("objective.tracks.title"),
			"detail": I18n.t("objective.tracks.detail", {
				"done": SmaAcademy.overall_progress(academy)["completed"],
				"total": SmaAcademy.overall_progress(academy)["total"],
			}),
			"target": "academy",
			"button": I18n.t("objective.goAcademy"),
			"pathHint": path_hint, "challenge": challenge_info,
		}
	if not is_fund_active() and not is_unit_complete("u32"):
		return {
			"act": 3, "actKey": "objective.act3",
			"title": I18n.t("objective.fund.title"),
			"detail": I18n.t("objective.fund.detail"),
			"target": "fund",
			"button": I18n.t("objective.goFund"),
			"pathHint": path_hint, "challenge": challenge_info,
		}
	if black_friday_unlocked() and not SmaBlackFriday.is_complete(black_friday):
		return {
			"act": 3, "actKey": "objective.act3",
			"title": I18n.t("objective.blackFriday.title"),
			"detail": I18n.t("objective.blackFriday.detail"),
			"target": "black_friday",
			"button": I18n.t("bf.start" if black_friday.is_empty() else "bf.resume"),
			"pathHint": path_hint, "challenge": challenge_info,
		}
	if not is_unit_complete("u32"):
		return {
			"act": 4, "actKey": "objective.act4",
			"title": I18n.t("objective.graduation.title"),
			"detail": I18n.t("objective.graduation.detail"),
			"target": "academy",
			"button": I18n.t("objective.goAcademy"),
			"pathHint": path_hint, "challenge": challenge_info,
		}
	return {
		"act": 4, "actKey": "objective.act4",
		"title": I18n.t("objective.mastery.title"),
		"detail": I18n.t("objective.mastery.detail"),
		"target": "story",
		"button": I18n.t("objective.goStory"),
		"pathHint": path_hint, "challenge": challenge_info,
	}


func _desk_objective() -> Dictionary:
	var day := get_day()
	var target := "dashboard"
	var title := "desk.inviteTitle"
	var detail := "desk.inviteBrief"
	var button := "nav.dashboard"
	var ticker := ""
	if day < SmaEarnings.OPENING_PREVIEW_DAY:
		title = "desk.previewTitle"
		detail = "desk.previewDetail"
		target = "trade"
		button = "desk.openTicket"
		ticker = SmaEarnings.OPENING_PREVIEW_TICKER
	elif day < FIRST_MANDATE_DAY:
		title = "desk.resultTitle"
		detail = "desk.waitForClient"
	return {
		"act": 1, "actKey": "desk.objective",
		"title": I18n.t(title),
		"detail": I18n.t(detail, {"date": SmaCalendar.iso_date(SmaEarnings.OPENING_PREVIEW_DAY)}),
		"target": target, "button": I18n.t(button), "ticker": ticker,
		"challenge": challenge_progress(),
	}


func academy_record_glossary(term_id: String) -> void:
	if SmaAcademy.record_glossary_visit(academy, term_id):
		_sync_achievements()
		academy_changed.emit()
		save_game(false)


func academy_complete_demo(demo_id: String) -> void:
	if not SmaAcademy.record_demo_completed(academy, demo_id):
		return
	academy_sync_practice()
	academy_changed.emit()
	save_game(false)
	toast_requested.emit(I18n.t("toast.demo_completed"))


func academy_record_financials(ticker: String) -> void:
	if not SmaAcademy.record_financials_viewed(academy, ticker):
		return
	academy_sync_practice()
	academy_changed.emit()
	save_game(false)


func academy_is_tool_unlocked(tool_id: String) -> bool:
	if sandbox_mode:
		return true
	return SmaAcademy.is_tool_unlocked(academy, tool_id, get_day())


func seat_tool_unlock_hint(tool_id: String) -> String:
	return I18n.t("desk.toolUnlock", {"days": maxi(0, SmaAcademy.tool_unlock_day(tool_id) - get_day())})


func multiasset_unlocked() -> bool:
	return sandbox_mode or SmaAcademy.is_unit_complete(academy, "u13") \
		or get_day() >= SmaAcademy.MULTIASSET_UNLOCK_DAY


func rival_leaderboard() -> Array:
	if exchange == null:
		return []
	var start_cash := float(exchange.state["account"].get("initialCash", START_CASH))
	var comparison_equity := exchange.equity() - float(career["riskReview"]["capital"])
	return SmaRivals.leaderboard(exchange.state, comparison_equity, start_cash)


func is_rival_gu_ahead() -> bool:
	if exchange == null:
		return false
	var start_cash := float(exchange.state["account"].get("initialCash", START_CASH))
	var gu := SmaRivals.gu_yan_snapshot(exchange.state, start_cash)
	return not bool(gu.get("marginCalled", false)) \
		and float(gu.get("equity", 0.0)) > exchange.equity() * 1.015


func is_rival_gu_margin_called() -> bool:
	if exchange == null:
		return false
	var start_cash := float(exchange.state["account"].get("initialCash", START_CASH))
	return bool(SmaRivals.gu_yan_snapshot(exchange.state, start_cash).get("marginCalled", false))


func academy_mark_language_switched() -> void:
	if bool(academy.get("languageSwitched", false)):
		return
	academy["languageSwitched"] = true
	_sync_achievements()
	academy_changed.emit()


func history_commit() -> void:
	SmaAcademy.record_milestone(academy, "history")
	_sync_achievements()
	save_game(false)
	state_changed.emit("history")


# ---------------------------------------------------------------------------
# Story host interface
# ---------------------------------------------------------------------------

func get_cash() -> float:
	return float(exchange.state["account"]["cash"]) if exchange != null else 0.0


func get_initial_cash() -> float:
	if exchange == null:
		return START_CASH
	return float(exchange.state["account"].get("initialCash", START_CASH))


func has_completed_mandate() -> bool:
	# The first client can already have rolled off the current mandate.
	return int(career.get("mandatesCompleted", 0)) > 0 \
		or String(mandate.get("status", "")) in ["completed", "graduated"] \
		or SmaMandate.CLIENT_ID in completed_mandate_clients()


func get_equity() -> float:
	return exchange.equity() if exchange != null else 0.0


func get_position_qty(ticker: String) -> int:
	if exchange == null:
		return 0
	return int(exchange.state["account"]["positions"].get(ticker.to_upper(), {}).get("qty", 0))


func recent_prints(ticker: String, limit: int = 16) -> Array:
	return exchange.recent_prints(ticker, limit) if exchange != null else []


func order_book_imbalance(ticker: String) -> Dictionary:
	return exchange.order_book_imbalance(ticker) if exchange != null \
		else {"bidVol": 0, "askVol": 0, "ratio": 0.0}


func get_trade_count() -> int:
	if exchange == null:
		return 0
	return exchange.state["account"]["trades"].size()


func get_day() -> int:
	return int(exchange.state["dayIndex"]) if exchange != null else 0


func localize(value: Variant) -> String:
	var text := I18n.resolve(value)
	if text.contains("{initialCash}"):
		text = text.replace("{initialCash}", SmaFormat.money(get_initial_cash()))
	if text.contains("{bailoutLine}"):
		text = text.replace("{bailoutLine}", SmaFormat.money(get_initial_cash() * 0.58))
	if text.contains("{crisisReturn}") and SmaBlackFriday.is_complete(black_friday):
		var snap := SmaBlackFriday.snapshot(black_friday.attempts[0])
		text = text.replace("{crisisReturn}",SmaFormat.pct(float(snap.navReturnPct),2))
	if text.contains("{fundName}"):
		var title := str(fund.get("name", "")).strip_edges() if is_fund_active() else ""
		text = text.replace("{fundName}", title if title != "" else I18n.t("fund.defaultName"))
	if text.contains("{originTitle}"):
		text = text.replace("{originTitle}", I18n.t(SmaProtagonist.origin_def(protagonist_origin()).titleKey))
	return text.replace("{playerName}", display_player_name())


func localize_milestone(value: Variant, context: Dictionary) -> String:
	var text := localize(value)
	if context.has("regime"):
		text = text.replace("{regime}", I18n.t(SmaMacro.regime_key(String(context["regime"]))))
		text = text.replace("{policy}", SmaFormat.pct_plain(float(context["policyRate"]), 1))
		text = text.replace("{inflation}", SmaFormat.pct_plain(float(context["inflation"]), 1))
	if context.has("rank"):
		text = text.replace("{rank}", str(int(context["rank"])))
	return text


func story_apply_milestone_choice(id: String, choice: String) -> void:
	if not _milestone_career() or is_fast_forwarding():
		return
	match [id, choice]:
		[SmaStoryService.BEAR_ARC, "lp_letter"]:
			_add_milestone_client_trust(5.0)
		[SmaStoryService.BEAR_ARC, "stress_data"]:
			_add_milestone_client_trust(3.0)
			career["reputation"] = int(career.get("reputation", 0)) + 2
			SmaMindset.award_discipline(SmaMindset.ensure_state(career), get_day(), 1)
		[SmaStoryService.MACRO_ARC, "compare_yields"]:
			SmaAcademy.award_xp(academy, "story:" + id, 40)
			academy_changed.emit()
		[SmaStoryService.MACRO_ARC, "hedge_plan"]:
			SmaMindset.award_discipline(SmaMindset.ensure_state(career), get_day(), 1)
		[SmaStoryService.TROPHY_ARC, "research"]:
			SmaWallet.credit(wallet, 500.0, "fund_award", get_day())
		[SmaStoryService.TROPHY_ARC, "team_dinner"]:
			_add_milestone_client_trust(3.0)
			var bonds := SmaDeskBonds.ensure_state(career)
			for character_id in SmaDeskBonds.character_ids():
				SmaDeskBonds.add_affinity(bonds, character_id, 6)
			_sync_office_financial_perks()
	state_changed.emit("story_choice")


func _add_milestone_client_trust(points: float) -> void:
	if is_fund_active():
		for client: Dictionary in fund["clients"]:
			client["trust"] = SmaFormat.round_to(clampf(float(client["trust"]) + points, 0.0, 100.0), 1)


func story_add_cash(amount: float, memo: String = "story") -> void:
	if exchange == null:
		return
	exchange.apply_cash_adjustment(amount, memo)
	state_changed.emit("story_cash")


## Story-driven subscription: a named client really joins the active fund,
## bringing principal and units into the simulated AUM.
func story_add_fund_client(client_name: String, principal: float,
		tag: String = "", risk: String = "medium") -> bool:
	if exchange == null or not is_fund_active():
		return false
	if tag != "":
		for entry in fund.get("clients", []):
			if String(entry.get("storyTag", "")) == tag:
				return false
	var day := int(exchange.state["dayIndex"])
	var candidate_id := "story-client-%d-%d" % [day, fund.get("clients", []).size()]
	var candidates: Array = fund.get("candidates", [])
	for entry in candidates:
		if String(entry.get("id", "")) == candidate_id:
			return false
	var risk_profile := risk if ["low", "medium", "high"].has(risk) else "medium"
	candidates.append({
		"id": candidate_id, "name": client_name, "typeKey": "individual",
		"risk": risk_profile, "horizon": "long", "liquidity": "medium",
		"principal": maxf(1000.0, principal),
	})
	fund["candidates"] = candidates
	var result := SmaFund.accept_client(fund, candidate_id, fund_metrics(), day)
	if not bool(result.get("ok", false)):
		var remaining: Array = []
		for entry in fund.get("candidates", []):
			if String(entry.get("id", "")) != candidate_id:
				remaining.append(entry)
		fund["candidates"] = remaining
		return false
	if tag != "":
		var accepted: Dictionary = result.get("client", {})
		var accepted_id := String(accepted.get("id", ""))
		for entry in fund.get("clients", []):
			if String(entry.get("id", "")) == accepted_id:
				entry["storyTag"] = tag
				break
	state_changed.emit("fund")
	return true


func toast(message: String) -> void:
	toast_requested.emit(message)


func is_unit_complete(unit_id: String) -> bool:
	return SmaAcademy.is_unit_complete(academy, unit_id)


func get_career_rank() -> int:
	return int(career.get("rank", 1))


func is_fund_active() -> bool:
	return String(fund.get("status", "none")) == "active"


func get_fund_drawdown() -> float:
	if not is_fund_active():
		return 0.0
	var m := fund_metrics()
	return float(m.get("drawdown", 0.0))


# ---------------------------------------------------------------------------
# Save / load
# ---------------------------------------------------------------------------

func start_sandbox(cash: float, seed_value: String, difficulty: String) -> Dictionary:
	if sandbox_mode:
		return {"ok": false, "error": "sandbox.errorActive"}
	if started and not save_game(false):
		return {"ok": false, "error": "toast.saveFailed"}
	var safe_difficulty := difficulty if ["easy", "normal", "hard"].has(difficulty) else "normal"
	var commission := 0.0 if safe_difficulty == "easy" else (
		3.0 if safe_difficulty == "hard" else 1.0)
	var safe_cash := clampf(cash, 1000.0, 10000000.0)
	var safe_seed := seed_value.strip_edges().substr(0, 48)
	if safe_seed == "":
		safe_seed = "sandbox-2026"
	sandbox_config = {"cash": safe_cash, "seed": safe_seed,
		"difficulty": safe_difficulty, "commission": commission}
	sandbox_mode = true
	intro = {}
	opening_gap = {}
	opening_gap_active = false
	black_friday = {}
	black_friday_active = false
	scenario_drill_active = false
	chart_drawings = {}
	exchange = SmaExchange.new(safe_seed, safe_cash, commission)
	academy = SmaAcademy.create_state()
	history = SmaHistoryService.new()
	challenges = SmaChallenges.create_state()
	career = SmaCareer.create_state()
	wallet = SmaWallet.create_state()
	quant = SmaQuant.default_config()
	fund = SmaFund.create_state()
	mandate = SmaMandate.create_state()
	opening_mandate_record = {}
	alerts = SmaAlerts.create_state()
	office = SmaOffice.create_state()
	last_close_recap = {}
	last_headline = {}
	_pending_headline = {}
	celebrate_day = -1
	_office_drill_day = -1
	_pending_recap = {}
	_last_interactive_spawn_day = -1
	narrative = SmaStoryService.new()
	narrative.setup(self)
	narrative.load_content()
	_connect_narrative()
	started = true
	paused = false
	speed = 1
	selected_ticker = "APLA"
	_last_day = 0
	_last_call_id = ""
	_story_pause = false
	_accum = 0.0
	_ui_accum = 0.0
	_autosave_accum = 0.0
	game_started.emit()
	state_changed.emit("sandbox")
	return {"ok": true}


func exit_sandbox() -> void:
	if not sandbox_mode:
		return
	sandbox_mode = false
	daily_sprint_active = false
	daily_sprint_code = ""
	if has_save() and load_game():
		return
	started = false
	exchange = null
	state_changed.emit("sandbox_exit")


# ---------------------------------------------------------------------------
# Pixel Office Renovation & Daily Same-Seed Sprint
# ---------------------------------------------------------------------------

func office_available_rp() -> int:
	return SmaOffice.available_rp(office, academy, career, get_trade_count())


func purchase_office_item(item_id: String) -> Dictionary:
	var result := SmaOffice.purchase_with_wallet(office, wallet, item_id, get_career_rank(), get_day())
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "office.errorUnknown"))
		return result
	_sync_office_financial_perks()
	if started and not sandbox_mode:
		save_game(false)
	state_changed.emit("office")
	return result


func toggle_office_item(item_id: String) -> bool:
	var shown := SmaOffice.toggle_visibility(office, item_id)
	if started and not sandbox_mode:
		save_game(false)
	state_changed.emit("office")
	return shown


func start_daily_sprint(raw_code: String = "") -> Dictionary:
	if sandbox_mode:
		exit_sandbox()
	var code := SmaDailyChallenge.sanitize_code(raw_code)
	var seed_val := SmaDailyChallenge.seed_for_code(code)
	var res := start_sandbox(SmaDailyChallenge.START_CASH, seed_val, "normal")
	if not bool(res.get("ok", false)):
		return res
	daily_sprint_active = true
	daily_sprint_code = code
	if narrative != null:
		for sid in narrative.stories.keys():
			narrative.seen[String(sid)] = true
	paused = true
	state_changed.emit("daily")
	return {"ok": true, "code": code, "seed": seed_val}


func daily_sprint_status() -> Dictionary:
	if exchange == null:
		return {}
	var account: Dictionary = exchange.state["account"]
	var total_trades: int = (account.get("trades", []) as Array).size() \
		+ (account.get("optionTrades", []) as Array).size() \
		+ (account.get("futuresTrades", []) as Array).size()
	var eval := SmaDailyChallenge.evaluate(
		SmaDailyChallenge.START_CASH,
		exchange.equity(),
		account.get("equityHistory", []),
		total_trades,
		int(exchange.state["dayIndex"])
	)
	var code := daily_sprint_code if daily_sprint_code != "" else SmaDailyChallenge.today_code()
	eval["code"] = code
	eval["seed"] = SmaDailyChallenge.seed_for_code(code)
	eval["playerName"] = display_player_name()
	return eval


func record_daily_sprint() -> Dictionary:
	var status := daily_sprint_status()
	if status.is_empty():
		return {}
	daily_records = SmaDailyChallenge.record_result(daily_records, status)
	SmaSaveService.write({"records": daily_records}, daily_records_path)
	SmaWebIo.flush_idb()
	state_changed.emit("daily")
	return status


func restart_sandbox() -> void:
	if not sandbox_mode:
		return
	var config := sandbox_config.duplicate(true)
	exit_sandbox()
	start_sandbox(float(config["cash"]), String(config["seed"]),
		String(config["difficulty"]))


func save_now() -> bool:
	return save_game(true)


func save_info() -> Dictionary:
	var path := save_path
	if not SmaSaveService.exists(path) or _keep_save_backup:
		path += ".bak"
	var exists := SmaSaveService.exists(path)
	var modified := 0
	if exists:
		modified = int(FileAccess.get_modified_time(path))
	return {"exists": exists, "modified": modified, "path": path if exists else save_path,
		"bytes": FileAccess.get_size(path) if exists else 0}


func reset_progress() -> void:
	restart()


func export_save(target_path: String) -> bool:
	var payload := SmaSaveService.read(save_path + (".bak" if _keep_save_backup else ""))
	if payload.is_empty() or not SmaSaveService.export_to(target_path, payload):
		return false
	toast_requested.emit(I18n.t("toast.exported"))
	return true


func export_save_web() -> bool:
	if started and not sandbox_mode:
		save_game(false)
	var payload := SmaSaveService.read(save_path + (".bak" if _keep_save_backup else ""))
	if payload.is_empty():
		toast_requested.emit(I18n.t("toast.no_save"))
		return false
	if not SmaWebIo.download_json(payload, "Farview_Save_Slot%d.json" % active_slot):
		return false
	toast_requested.emit(I18n.t("toast.exported"))
	return true


func import_save(source_path: String) -> bool:
	var payload := SmaSaveService.read(source_path)
	return import_save_payload(payload)


func import_save_payload(payload: Dictionary) -> bool:
	var loaded := _decode_save(payload)
	if loaded.is_empty():
		toast_requested.emit(I18n.t("toast.importInvalid"))
		return false
	if not _write_save(payload):
		toast_requested.emit(I18n.t("toast.saveFailed"))
		return false
	_apply_loaded_save(loaded)
	toast_requested.emit(I18n.t("toast.importOk"))
	return true


func import_save_json_text(raw_json: String) -> bool:
	var parsed: Variant = SmaSaveCodec.parse_payload(raw_json)
	if typeof(parsed) != TYPE_DICTIONARY:
		toast_requested.emit(I18n.t("toast.importInvalid"))
		return false
	return import_save_payload(parsed as Dictionary)


func has_save() -> bool:
	return SmaSaveService.exists(save_path) or SmaSaveService.exists(save_path + ".bak")


func save_game(manual: bool = true) -> bool:
	if _settling_session:
		return false
	if sandbox_mode:
		if manual:
			toast_requested.emit(I18n.t("sandbox.noSave"))
		return false
	if not started or exchange == null:
		return false
	var payload := SmaSaveCodec.build_payload(self, SAVE_VERSION)
	var ok := _write_save(payload)
	if ok:
		game_saved.emit()
		if manual:
			toast_requested.emit(I18n.t("toast.saved"))
	elif manual:
		toast_requested.emit(I18n.t("toast.saveFailed"))
	return ok


func _write_save(payload: Dictionary) -> bool:
	if not SmaSaveService.write(payload, save_path, _keep_save_backup):
		return false
	_keep_save_backup = false
	SmaWebIo.flush_idb()
	return true


func load_game() -> bool:
	var loaded := _decode_save(SmaSaveService.read(save_path))
	_keep_save_backup = loaded.is_empty()
	if _keep_save_backup:
		loaded = _decode_save(SmaSaveService.read(save_path + ".bak"))
	if loaded.is_empty():
		toast_requested.emit(I18n.t("toast.no_save"))
		return false
	_apply_loaded_save(loaded)
	if _keep_save_backup:
		toast_requested.emit(I18n.t("toast.backupLoaded"))
	return true


func _decode_save(payload: Dictionary) -> Dictionary:
	return SmaSaveCodec.decode(self, payload, SAVE_VERSION, INTRO_TICKER)


func _apply_loaded_save(loaded: Dictionary) -> void:
	_fast_forward_active = false
	_jump.clear()
	exchange = loaded["exchange"]
	academy = loaded["academy"]
	challenges = loaded["challenges"]
	career = loaded["career"]
	wallet = loaded["wallet"]
	_sync_career_margin_limit()
	quant = loaded["quant"]
	fund = loaded["fund"]
	mandate = loaded.get("mandate", SmaMandate.create_state())
	opening_mandate_record = loaded.get("openingMandateRecord", {})
	alerts = loaded["alerts"]
	office = loaded.get("office", SmaOffice.create_state())
	_apply_run_rules()
	_sync_office_financial_perks()
	last_close_recap = loaded.get("lastCloseRecap", {})
	last_headline = {}
	_pending_headline = {}
	celebrate_day = get_day() if _has_trophy_today() else -1
	_office_drill_day = -1
	_pending_recap = {}
	_last_interactive_spawn_day = -1
	daily_sprint_active = false
	daily_sprint_code = ""
	intro = loaded["intro"]
	opening_gap = loaded["openingGap"]
	opening_gap_active = false
	black_friday = loaded.get("blackFriday", {})
	black_friday_active = false
	scenario_drill_active = false
	history = loaded["history"]
	narrative = loaded["narrative"]
	var restored := SmaEndgame.restore_main_cgs(legacy, narrative.seen)
	restored = SmaEndgame.restore_season2_cgs(legacy, narrative.seen) or restored
	if SmaEndgame.restore_character_cgs(legacy, career.get("bonds")) or restored:
		_save_legacy()
	_unlock_current_cg()
	narrative.set_flag("originId", protagonist_origin())
	narrative.set_flag("presetId", current_preset_id())
	film_id = ""
	if exchange.state.get("openingPreview", false):
		narrative.set_flag("operating_career", true)
	_connect_narrative()
	chart_drawings = loaded.get("chartDrawings", {})
	active_trade_book = "personal"
	var saved_settings: Dictionary = loaded["settings"]
	settings["ffStopDailyMovePct"] = SmaFastForward.DEFAULT_MOVE_PCT
	for key in saved_settings:
		if key not in GLOBAL_PREFERENCES:
			settings[key] = saved_settings[key]
	var legacy_preferences := saved_settings.duplicate()
	if not bool(saved_settings.get("pixelMigrated", false)):
		legacy_preferences["theme"] = "pixel"
		settings["pixelMigrated"] = true
	if String(saved_settings.get("fontScale", "")) == "":
		legacy_preferences["fontScale"] = "comfortable"
	_apply_preference_values(legacy_preferences)
	_apply_preference_values(_saved_preferences)
	var nav_mode: Variant = saved_settings.get("navMode")
	if nav_mode not in ["guided", "full"]:
		nav_mode = "full" if not has_intro_task() and get_day() >= 3 else "guided"
	settings["navMode"] = nav_mode
	_apply_preferences()
	if not settings_path.is_empty() and not GLOBAL_PREFERENCES.all(func(key): return _saved_preferences.has(key)):
		save_preferences(GLOBAL_PREFERENCES)
	selected_ticker = String(loaded["selectedTicker"])
	if not exchange.state["companies"].has(selected_ticker):
		selected_ticker = "APLA"
	var known_tickers: Dictionary = exchange.state["companies"]
	var kept_watch: Array = []
	for symbol in alerts["watchlist"]:
		if known_tickers.has(String(symbol)):
			kept_watch.append(String(symbol))
	alerts["watchlist"] = kept_watch
	var kept_alerts: Array = []
	for alert in alerts["alerts"]:
		if known_tickers.has(String(alert.get("ticker", ""))):
			kept_alerts.append(alert)
	alerts["alerts"] = kept_alerts
	started = true
	sandbox_mode = false
	var halt: Dictionary = SmaMicroEvents.ensure_state(career)["activeHalt"]
	_sync_halt_schedule(halt)
	var recovered_halt := exchange.settle_expired_halts()
	SmaMicroEvents.expire_halt(career, get_day())
	if recovered_halt:
		exchange.record_equity_snapshot()
	_sync_license_perks()
	paused = is_career_suspended()
	var saved_speed := int(settings.get("speed", 1))
	speed = saved_speed if SPEEDS.has(saved_speed) else 1
	_accum = 0.0
	_ui_accum = 0.0
	_autosave_accum = 0.0
	_last_day = int(exchange.state["dayIndex"])
	_reconcile_quant_bots()
	_last_call_id = _current_call_id()
	_story_pause = narrative.is_active()
	if loaded.get("inferQuests",false):
		for order in exchange.state.get("orders",[]):
			if order.get("owner")=="player" and order.get("type")=="limit" and order.get("filledQty",0)>0:
				career.quests.facts.limitFill = true
		if mandate.get("status")=="completed" and mandate.get("maxDrawdownPct",0)<5:
			career.quests.facts.lowRiskDelivery = true
		career.protagonist.noteStage = 4 if SmaBlackFriday.is_complete(black_friday) else (3 if is_fund_active() else (2 if has_mandate_record() else 1))
		sync_quests(true)
	else:
		career.quests.endingReadiness = SmaQuests.ending_compass(quest_snapshot())
	Platform.sync_achievements(academy.get("achievements", []))
	game_loaded.emit()
	state_changed.emit("loaded")
	if not _story_pause and get_day() == 0 and not narrative.seen.has("opening") and exchange.state.get("openingPreview", false):
		narrative.handle_event("game_new", {})
	if recovered_halt:
		save_game(false)
	if _story_pause:
		story_changed.emit()


func delete_save() -> void:
	SmaSaveService.clear(save_path)
	_keep_save_backup = false
	toast_requested.emit(I18n.t("toast.deleted"))


func select_save_slot(slot: int) -> String:
	active_slot = clampi(slot, 1, SmaSaveService.SLOT_COUNT)
	save_path = SmaSaveService.slot_path(active_slot)
	_keep_save_backup = false
	save_preferences()
	state_changed.emit("slot")
	return save_path


func save_slots() -> Array:
	return SmaSaveService.list_slots()


func delete_save_slot(slot: int) -> void:
	var path := SmaSaveService.slot_path(slot)
	SmaSaveService.clear(path)
	if path == save_path:
		_keep_save_backup = false
	toast_requested.emit(I18n.t("toast.deleted"))
	state_changed.emit("slot")


func fund_awards() -> Array:
	if fund.is_empty() or typeof(fund.get("awards")) != TYPE_ARRAY:
		return []
	return (fund["awards"] as Array).duplicate(true)


func days_until_fund_award() -> int:
	if exchange == null or not is_fund_active():
		return SmaEndgame.AWARD_INTERVAL
	return SmaEndgame.days_until_next_award(fund, get_day())


func _prestige_items_owned() -> int:
	var count := 0
	for item in SmaOffice.ITEMS:
		if bool(item.get("prestige", false)) and SmaOffice.is_owned(office, String(item["id"])):
			count += 1
	return count


func ending_snapshot() -> Dictionary:
	var equity_now := get_equity()
	var start_cash := float(exchange.state["account"].get("initialCash", START_CASH)) \
		if exchange != null else START_CASH
	var eq_hist: Array = exchange.state["account"].get("equityHistory", []) if exchange != null else []
	var peak := start_cash
	var max_dd := 0.0
	for point in eq_hist:
		var val := float(point.get("equity", start_cash))
		peak = maxf(peak, val)
		if peak > 0.0:
			max_dd = maxf(max_dd, (peak - val) / peak * 100.0)
	if equity_now > 0.0:
		peak = maxf(peak, equity_now)
		max_dd = maxf(max_dd, (peak - equity_now) / peak * 100.0)
	var active_f := is_fund_active()
	var fm: Dictionary = fund_metrics() if active_f else {}
	var bots_summary: Dictionary = quant_bots_summary() if exchange != null else {}
	var live_bots := int(bots_summary.get("activeCount",0))
	var perks := office_perks()
	return {
		"playerName": display_player_name(),
		"day": get_day(),
		"date": SmaCalendar.iso_date(get_day()),
		"presetId": String(career.get("presetId", "standard")),
		"activeModifiers": career.get("activeModifiers",[]).duplicate(),
		"ngCycle": int(career.get("ngCycle", 0)),
		"careerRank": int(career.get("rank", 1)),
		"equity": equity_now,
		"netReturnPct": SmaFormat.round_to(trading_return_pct(), 2),
		"maxDrawdownPct": SmaFormat.round_to(max_dd, 2),
		"fundActive": active_f,
		"fundAum": float(fm.get("nav", 0.0)) if active_f else 0.0,
		"fundReturnPct": float(fm.get("totalReturn", 0.0)) if active_f else 0.0,
		"avgTrust": SmaEndgame.average_client_trust(fund) if active_f else 0.0,
		"trophies": SmaEndgame.total_fund_trophies(fund),
		"hasGoldPodium": SmaEndgame.has_award_badge(fund, "gold_podium"),
		"hasIronShield": SmaEndgame.has_award_badge(fund, "iron_shield"),
		"boardroomResolved": int(fund.get("boardroom", {}).get("resolvedCount", 0)),
		"blackFridayDone": SmaBlackFriday.is_complete(black_friday),
		"graduated": narrative != null and narrative.seen.has("epilogue"),
		"clientTrustFlag": narrative.flags.get("client_trust","") if narrative else "",
		"crisisChoiceFlag": narrative.flags.get("crisis_choice","") if narrative else "",
		"fundCloseReason": fund.get("closeReason",""),
		"linLanTruthUnlocked": narrative != null and narrative.flags.get("lin_lan_truth_unlocked",false),
		"mandatesDone": completed_mandate_clients().size(),
		"prestigeCount": _prestige_items_owned(),
		"hasQuantCluster": bool(perks.get("hasQuantCluster", false)),
		"liveBots": live_bots,
		"fundLinked": active_f and bots_summary.get("bots",[]).any(func(b):return b.fundLinked),
		"quantPlanEnabled": bool(fund.get("quantPlan", {}).get("enabled", false)),
	}


func current_ending() -> Dictionary:
	return SmaEndgame.evaluate_ending(ending_snapshot())


func ending_codex() -> Array[Dictionary]:
	return SmaEndgame.evaluate_all_progress(ending_snapshot(), legacy)


func can_archive_ending() -> bool:
	if exchange == null or sandbox_mode or daily_sprint_active:
		return false
	return SmaEndgame.can_archive_career(ending_snapshot())


func archive_career_ending(start_ng_plus: bool = false, next_preset: String = "standard") -> Dictionary:
	if not can_archive_ending():
		return {"ok": false, "error": "legacy.errorTooEarly"}
	var snap := ending_snapshot()
	var previous := legacy.duplicate(true)
	var recorded := SmaEndgame.record_run(legacy, snap)
	if not _save_legacy():
		legacy = previous
		return {"ok": false, "error": "toast.saveFailed"}
	var ending: Dictionary = recorded["ending"]
	var title := I18n.t(String(ending["titleKey"]))
	if start_ng_plus:
		var chosen := next_preset if CAREER_PRESETS.has(next_preset) else "standard"
		new_game_preset(chosen)
		sound_requested.emit("ending_seal")
		toast_requested.emit(I18n.t("legacy.ngStartedToast", {
			"cycle": int(recorded["cycle"]),
			"ending": title,
			"bonus": SmaFormat.money(float(recorded["nextWalletBonus"])),
		}))
	else:
		celebrate_day = get_day()
		toast_requested.emit(I18n.t("legacy.archivedToast", {
			"ending": title,
			"cycle": int(recorded["cycle"]),
		}))
		push_headline("headline.kicker.ending", String(ending["titleKey"]),
			String(ending["epilogueKey"]), "milestone",
			"%s · NG+%d" % [String(ending["tier"]), int(recorded["cycle"])],
			"career", {}, "ending_seal")
		state_changed.emit("career")
	recorded["ok"] = true
	return recorded


func graduation_report() -> Dictionary:
	var equity_now := get_equity()
	var start_cash := float(exchange.state["account"].get("initialCash", START_CASH)) \
		if exchange != null else START_CASH
	var net_return := trading_return_pct()
	var rev: Dictionary = review_summary() if exchange != null else {}
	var overall := SmaAcademy.overall_progress(academy)
	var branches_done := 0
	for entry in SmaAcademy.branch_units():
		if SmaAcademy.is_unit_complete(academy, String(entry["id"])):
			branches_done += 1
	var rank_num := int(career.get("rank", 1))
	var rank_def := SmaCareer.rank_def(rank_num)
	var certs: Array = career.get("certificates", [])
	var seen_map: Dictionary = narrative.seen if narrative != null else {}
	var flags_map: Dictionary = narrative.flags if narrative != null else {}
	var graduated := is_unit_complete("u32") \
		or bool(seen_map.get("epilogue", false)) \
		or bool(seen_map.get("graduation", false)) \
		or bool(seen_map.get("graduation_unfunded", false))
	var eq_hist: Array = exchange.state["account"].get("equityHistory", []) if exchange != null else []
	var peak := start_cash
	var max_dd := 0.0
	for point in eq_hist:
		var val := float(point.get("equity", start_cash))
		peak = maxf(peak, val)
		if peak > 0.0:
			max_dd = maxf(max_dd, (peak - val) / peak * 100.0)
	if equity_now > 0.0:
		peak = maxf(peak, equity_now)
		max_dd = maxf(max_dd, (peak - equity_now) / peak * 100.0)
	return {
		"version": String(ProjectSettings.get_setting("application/config/version", "beta-06")),
		"playerName": display_player_name(),
		"day": get_day(),
		"date": SmaCalendar.iso_date(get_day()),
		"graduated": graduated,
		"startEquity": start_cash,
		"equity": equity_now,
		"netReturnPct": SmaFormat.round_to(net_return, 2),
		"goldSeal": bool(office_perks()["hasGoldSeal"]),
		"maxDrawdownPct": SmaFormat.round_to(max_dd, 2),
		"winRatePct": float(rev.get("winRatePct", 0.0)),
		"totalTrades": get_trade_count(),
		"realizedPnl": float(rev.get("realizedPnl", 0.0)),
		"careerRank": rank_num,
		"careerRankKey": String(rank_def.get("titleKey", "career.rank.retail.title")),
		"unitsDone": int(overall.get("completed", 0)),
		"unitsTotal": int(overall.get("total", 32)),
		"branchesDone": branches_done,
		"xp": int(academy.get("xp", 0)),
		"certificatesCount": certs.size(),
		"achievementsCount": academy.get("achievements", []).size(),
		"achievementsTotal": SmaAcademy.ACHIEVEMENTS.size(),
		"storiesSeen": seen_map.size(),
		"storiesTotal": narrative.stories.size() if narrative != null else 16,
		"endingPath": String(flags_map.get("ending_path", "")),
		"crisisChoice": String(flags_map.get("crisis_choice", "")),
		"decisions": flags_map.duplicate(true),
		"fundActive": is_fund_active(),
		"fundName": String(fund.get("name", "")) if is_fund_active() else "",
		"fundAum": float(fund_metrics().get("nav", 0.0)) if is_fund_active() else 0.0,
		"trophies": SmaEndgame.total_fund_trophies(fund),
		"boardroomResolved": int(fund.get("boardroom", {}).get("resolvedCount", 0)),
		"presetId": String(career.get("presetId", "standard")),
		"originId": protagonist_origin(),
		"activeModifiers": career.get("activeModifiers", []).duplicate(),
		"seasonTwoApex": bool(career.get("seasonTwo", {}).get("apexCompleted", false)),
		"ngCycle": int(career.get("ngCycle", 0)),
		"ending": current_ending(),
	}


func export_graduation_report(path: String) -> bool:
	var report := graduation_report()
	var ok := SmaSaveService.export_to(path, report)
	SmaWebIo.flush_idb()
	if ok and SmaWebIo.is_web():
		SmaWebIo.download_json(report, "Farview_Report_Slot%d.json" % active_slot)
	toast_requested.emit(I18n.t("story.reportExported" if ok else "toast.saveFailed"))
	return ok


func _current_call_id() -> String:
	if exchange == null:
		return ""
	var call: Variant = exchange.state["account"]["margin"].get("call", null)
	return String(call.get("id", "")) if call != null else ""


# ---------------------------------------------------------------------------
# Trading Psychology ("盘感 / 心态" — SmaMindset)
# ---------------------------------------------------------------------------

func _record_mindset_fill(fill: Dictionary) -> void:
	if exchange == null or sandbox_mode or daily_sprint_active:
		return
	var st := SmaMindset.ensure_state(career)
	var tk := String(fill.get("ticker", ""))
	var pos_map: Dictionary = exchange.state["account"].get("positions", {})
	var pos_val := 0.0
	if tk != "" and pos_map.has(tk):
		var pos: Dictionary = pos_map[tk]
		var q_last := float(exchange.quote(tk).get("last", pos.get("avgCost", 0.0)))
		pos_val = float(pos.get("qty", 0)) * q_last
	var prev_state := String(st.get("state", "calm"))
	if fill.get("action") in ["closeLong", "closeShort"] and not fill.has("botId") and not fill.has("book"):
		var realized := float(fill.get("realized",0.0))
		var milestone := SmaCareer.record_close(career, realized)
		if not _fast_forward_active:
			if milestone > 0:
				sound_requested.emit("streak_up")
				close_feedback.emit(milestone, realized, "gu_yan" if milestone == 2 else ("chen_xi" if milestone == 3 else "lin_lan"))
			elif realized < -0.01:
				var stop: bool = fill.get("stopTriggered",false)
				if stop or (prev_state != "tilted" and -realized <= 0.025 * get_equity()):
					close_feedback.emit(0, realized, "su_he")
	var res := SmaMindset.record_fill(st, fill, get_equity(), pos_val, get_day(),origin_traits().lossIntensityMult)
	if bool(res.get("changed", false)) and not _fast_forward_active:
		var next_state := String(res.get("state", "calm"))
		if next_state in ["tilted", "euphoric"] or (next_state == "focused" and prev_state != "focused"):
			toast_requested.emit(I18n.t("mindset.toastShift", {
				"state": I18n.t("mindset.state.%s.title" % next_state),
			}))


func _advance_mindset_and_visitors(day_after: int) -> void:
	if exchange == null or sandbox_mode or daily_sprint_active:
		return
	var st := SmaMindset.ensure_state(career)
	var eq_hist: Array = exchange.state["account"].get("equityHistory", [])
	var eq_now := get_equity()
	var daily_ret := 0.0
	var peak_eq := maxf(eq_now, float(exchange.state["account"].get("initialCash", START_CASH)))
	for row in eq_hist:
		if typeof(row) == TYPE_DICTIONARY:
			peak_eq = maxf(peak_eq, float(row.get("equity", 0.0)))
	if eq_hist.size() >= 2:
		var prev_eq := float(eq_hist[eq_hist.size() - 2].get("equity", eq_now))
		if prev_eq > 0.01:
			daily_ret = (eq_now - prev_eq) / prev_eq * 100.0
	var dd_pct := ((peak_eq - eq_now) / peak_eq * 100.0) if peak_eq > 0.01 else 0.0
	SmaMindset.advance_day(st, day_after, daily_ret, dd_pct)

	# Spotlight ticker comes from active theme wave hot sector when available.
	var spotlight := "APLA"
	var wave := active_market_theme()
	var hot_secs: Array = wave.get("hot", [])
	if not hot_secs.is_empty():
		var catalog := SmaCompanyCatalog.load_companies()
		var tkeys := catalog.keys()
		tkeys.sort()
		for tk_raw in tkeys:
			var co: Dictionary = catalog[tk_raw]
			if hot_secs.has(String(co.get("sector", ""))):
				spotlight = String(tk_raw)
				break
	var seed_str := String(exchange.state.get("seed", DEFAULT_SEED))
	var v_res := SmaVisitors.advance_day(office, day_after,
		seed_str, spotlight, _last_interactive_spawn_day != day_after)
	var spawned: Dictionary = v_res.get("spawned", {})
	if not spawned.is_empty():
		_last_interactive_spawn_day = day_after
	if not spawned.is_empty() and not _fast_forward_active:
		var vid := String(spawned["id"])
		sound_requested.emit("visitor_knock")
		toast_requested.emit(I18n.t("visitor.toastArrived", {
			"name": I18n.t("visitor.%s.name" % vid),
		}))

	# 1. IPO Bookbuilding, Debut Bell & Lockup tick
	var policy_rate := float(exchange.state.get("macro", {}).get("policyRate", 3.5))
	var ipo_res := SmaIpoDesk.advance_day(career, wallet, day_after, seed_str,
		policy_rate, wave, office, int(career.get("reputation", 0)), exchange.state,
		_last_interactive_spawn_day != day_after)
	var ipo_spawned: Dictionary = ipo_res["spawned"]
	if not ipo_spawned.is_empty():
		_last_interactive_spawn_day = day_after
	var ipo_listed: Dictionary = ipo_res.get("listed", {})
	if not ipo_listed.is_empty():
		var isym := String(ipo_listed["symbol"])
		var ipop := float(ipo_listed["debutPopPct"])
		push_headline("headline.kicker.ipo",
			"ipo.headline.debutTitle",
			"ipo.headline.debutBody",
			"bull" if ipop >= 0.0 else "crisis",
			"%s %s" % [isym, SmaFormat.pct(ipop, 1)],
			"news", {
				"symbol": isym,
				"name": I18n.t("ipo.issuer.%s.name" % isym),
				"price": SmaFormat.money(float(ipo_listed["debutPrice"])),
				"pop": SmaFormat.pct(ipop, 1),
				"shares": int(ipo_listed["shares"]),
			}, "ipo_bell")
	elif not ipo_spawned.is_empty() and not _fast_forward_active:
		var nsym := String(ipo_spawned["symbol"])
		toast_requested.emit(I18n.t("ipo.toastOpen", {
			"symbol": nsym, "name": I18n.t("ipo.issuer.%s.name" % nsym),
		}))
	var ipo_auto: Dictionary = ipo_res.get("autoSettled", {})
	if bool(ipo_auto.get("ok", false)):
		_add_session_update("ipo.toastAutoExit", {
			"symbol": String(ipo_auto["symbol"]),
			"pnl": SmaFormat.signed_money(float(ipo_auto["netPnl"])),
		})

	# 2. Live 1v1 Rival Duels & Championship Cup tick
	var init_cash := float(exchange.state["account"].get("initialCash", START_CASH))
	var duel_res := SmaDuels.advance_day(career, wallet, exchange.state, eq_now, init_cash, day_after)
	if _milestone_career() and narrative != null and day_after >= SmaSeasonTwo.RIVAL_START_DAY:
		var s2_metric := float(fund_metrics().get("navPerUnit", 1.0)) * 100000.0 if is_fund_active() else eq_now
		var s2_res := SmaSeasonTwo.advance_day(career, day_after, s2_metric, exchange.state, wallet, bool(narrative.seen.get("epilogue", false)))
		if bool(s2_res.get("rivalSettled", false)):
			if not _fast_forward_active:
				sound_requested.emit("duel_gong")
				if String(s2_res.get("rivalOutcome", "")) == "won":
					sound_requested.emit("stamp_slam")
			narrative.handle_event("story_s2_rival_verdict")
	if bool(duel_res.get("settled", false)):
		var out_str := String(duel_res["outcome"])
		if not _fast_forward_active:
			sound_requested.emit("duel_gong")
			if out_str == "win": sound_requested.emit("stamp_slam")
		var fid := String(duel_res["formatId"])
		var d_xp := SmaOffice.scaled_xp(office, int(duel_res.get("xp", 40)))
		academy["xp"] = int(academy.get("xp", 0)) + d_xp
		var d_rep := int(duel_res.get("rep", 0))
		if d_rep > 0:
			career["reputation"] = maxi(0, int(career.get("reputation", 0)) + d_rep)
		var b_targets: Array = duel_res.get("bondTargets", [])
		var b_gain := int(duel_res.get("bondGain", 0))
		if b_gain > 0 and not b_targets.is_empty():
			var db := SmaDeskBonds.ensure_state(career)
			for bt in b_targets:
				SmaDeskBonds.add_affinity(db, String(bt), b_gain)
		if out_str == "win":
			SmaMindset.adjust(SmaMindset.ensure_state(career), 8.0, 6.0, day_after, "mindset.trigger.winFlow")
		var d_prize := float(duel_res.get("prize", 0.0))
		push_headline("headline.kicker.duel",
			"duel.headline.%sTitle" % out_str,
			"duel.headline.%sBody" % out_str,
			"milestone" if out_str == "win" else ("wave" if out_str == "draw" else "crisis"),
			("+%s" % SmaFormat.money(d_prize)) if d_prize > 0.0 else I18n.t("duel.outcome." + out_str),
			"challenges", {
				"match": I18n.t("duel.format.%s.title" % fid),
				"prize": SmaFormat.money(d_prize),
				"pscore": SmaFormat.pct(float(duel_res["playerScore"]), 2),
				"rscore": SmaFormat.pct(float(duel_res["bestRivalScore"]), 2),
			}, "award_fanfare" if out_str == "win" else "ending_seal")
		academy_changed.emit()


func _sync_halt_schedule(halt: Dictionary) -> void:
	if halt.is_empty():
		return
	var ticker := String(halt["ticker"])
	var company: Dictionary = exchange.state["companies"].get(ticker, {})
	if company.is_empty() or company.has("haltReopenMultiplier"):
		return
	var expiry := int(halt["expiresDay"])
	var reopen_day := expiry + 1
	var seed_str := String(exchange.state["seed"])
	var wave := SmaMarketThemes.active(reopen_day, seed_str)
	var gap := SmaMicroEvents.halt_gap(String(halt["id"]), reopen_day, seed_str, wave)
	exchange.schedule_trading_halt(ticker, expiry, 1.0 + gap)


func _advance_micro_events(day_after: int) -> void:
	var seed_str := String(exchange.state["seed"])
	var ref_prices := {}
	for hdef in SmaMicroEvents.HALT_AUCTIONS:
		var htk := String(hdef["ticker"])
		var hq := exchange.quote(htk)
		if not hq.is_empty():
			ref_prices[htk] = float(hq.get("last", 120.0))
	var micro_res := SmaMicroEvents.advance_day(career, day_after, seed_str, ref_prices,
		exchange.news_today(), has_opening_desk())
	var hspawn: Dictionary = micro_res.get("haltSpawned", {})
	_sync_halt_schedule(hspawn)
	if not hspawn.is_empty() and not _fast_forward_active:
		sound_requested.emit("auction_chime")
		toast_requested.emit(I18n.t("micro.halt.toastOpen", {
			"ticker": String(hspawn["ticker"]),
		}))


func mindset_summary() -> Dictionary:
	var st := SmaMindset.ensure_state(career)
	var has_esp := SmaOffice.is_owned(office, "espresso_bar")
	return SmaMindset.summary(st, get_day() if exchange != null else 0, has_esp)


func mindset_order_advisory(order_weight_pct: float) -> Dictionary:
	var st := SmaMindset.ensure_state(career)
	return SmaMindset.order_advisory(st, order_weight_pct)


func apply_mindset_action(action_id: String) -> Dictionary:
	if exchange == null or not started:
		return {"ok": false, "error": "game.notStarted"}
	var st := SmaMindset.ensure_state(career)
	var has_esp := SmaOffice.is_owned(office, "espresso_bar")
	var res := SmaMindset.apply_action(st, action_id, get_day(), has_esp,origin_traits().recoveryMult)
	if not bool(res.get("ok", false)):
		last_error = String(res.get("error", "mindset.errorCooldown"))
		order_rejected.emit(last_error)
		return res
	var base_xp := int(res.get("xp", 0))
	if action_id=="journal": base_xp = roundi(base_xp*origin_traits().reviewXpMult)
	var bonus_mult := 1.0 + float(SmaMindset.xp_bonus_pct(st)) / 100.0
	var gained := SmaOffice.scaled_xp(office, int(roundf(float(base_xp) * bonus_mult)))
	if gained > 0:
		academy["xp"] = int(academy.get("xp", 0)) + gained
	res["xpGained"] = gained
	if not _fast_forward_active:
		sound_requested.emit("mindset_calm")
	toast_requested.emit(I18n.t("mindset.toastAction", {
		"action": I18n.t("mindset.action.%s.title" % action_id),
		"state": I18n.t("mindset.state.%s.title" % String(res["state"])),
		"xp": gained,
	}))
	save_game(false)
	academy_changed.emit()
	state_changed.emit("mindset")
	return res


# ---------------------------------------------------------------------------
# Long/Short Hedge Fund Operations (SmaHedgeOps)
# ---------------------------------------------------------------------------

func fund_short(ticker: String, qty: int) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	if is_career_suspended():
		return _reject_order("wallet.reviewTradingBlocked")
	var beta_before := _beta_before_fund_ticker(ticker)
	var result := SmaFund.short_sell(fund, fund_quotes(), ticker, qty,
		int(exchange.state["dayIndex"]))
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "fund.errorNotActive"))
		order_rejected.emit(last_error)
		return result
	_record_fund_beta_reduction(beta_before)
	if not _fast_forward_active:
		sound_requested.emit("hedge_exec")
	_institutional_fill("fund",fund.account.trades.back(),result.get("realized",0))
	save_game(false)
	state_changed.emit("fund")
	return result


func fund_cover(ticker: String, qty: int) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	if is_career_suspended():
		return _reject_order("wallet.reviewTradingBlocked")
	var beta_before := _beta_before_fund_ticker(ticker)
	var result := SmaFund.cover(fund, fund_quotes(), ticker, qty,
		int(exchange.state["dayIndex"]))
	if not bool(result.get("ok", false)):
		last_error = String(result.get("error", "fund.errorNotActive"))
		order_rejected.emit(last_error)
		return result
	_record_fund_beta_reduction(beta_before)
	_institutional_fill("fund",fund.account.trades.back(),result.get("realized",0))
	save_game(false)
	state_changed.emit("fund")
	return result


func fund_exposure_summary() -> Dictionary:
	if exchange == null or not is_fund_active():
		return {}
	return SmaHedgeOps.exposure_summary(fund, fund_quotes(), SmaCompanyCatalog.load_companies())


func fund_suggested_pairs() -> Array[Dictionary]:
	if exchange == null:
		return []
	return SmaHedgeOps.suggested_pairs(fund_quotes(), SmaCompanyCatalog.load_companies(), active_market_theme())


func _beta_before_fund_ticker(ticker: String) -> float:
	return float(fund_exposure_summary().get("netBeta", NAN)) if ticker.to_upper() == SmaHedgeOps.HEDGE_TICKER else NAN


func _record_fund_beta_reduction(before: float) -> void:
	if is_finite(before):
		var after := float(fund_exposure_summary().get("netBeta", 0.0))
		_record_practical_trade("beta_control_drill", {"betaReduction": absf(before) - absf(after)})


func execute_fund_pair(long_ticker: String, short_ticker: String, leg_notional: float) -> Dictionary:
	if exchange == null or not is_fund_active():
		return {"ok": false, "error": "fund.errorNotActive"}
	if is_career_suspended():
		return _reject_order("wallet.reviewTradingBlocked")
	var beta_before := float(fund_exposure_summary()["netBeta"])
	var res := SmaHedgeOps.execute_pair(fund, fund_quotes(), long_ticker, short_ticker,
		leg_notional, get_day())
	if not bool(res.get("ok", false)):
		last_error = String(res.get("error", "hedge.errorPairFailed"))
		order_rejected.emit(last_error)
		return res
	career.quests.facts.pairTrade = true
	_record_fund_beta_reduction(beta_before)
	var bonds := SmaDeskBonds.ensure_state(career)
	SmaDeskBonds.add_affinity(bonds, "chen_xi", 2)
	if not _fast_forward_active:
		sound_requested.emit("hedge_exec")
	toast_requested.emit(I18n.t("hedge.toastPair", {
		"long": String(res["longTicker"]),
		"short": String(res["shortTicker"]),
		"lqty": int(res["longQty"]),
		"sqty": int(res["shortQty"]),
	}))
	save_game(false)
	state_changed.emit("fund")
	return res


func execute_fund_beta_hedge() -> Dictionary:
	if exchange == null or not is_fund_active():
		return {"ok": false, "error": "fund.errorNotActive"}
	if is_career_suspended():
		return _reject_order("wallet.reviewTradingBlocked")
	var res := SmaHedgeOps.execute_beta_hedge(fund, fund_quotes(),
		SmaCompanyCatalog.load_companies(), get_day())
	if not bool(res.get("ok", false)):
		last_error = String(res.get("error", "hedge.errorAlreadyNeutral"))
		order_rejected.emit(last_error)
		return res
	var bonds := SmaDeskBonds.ensure_state(career)
	SmaDeskBonds.add_affinity(bonds, "su_he", 2)
	_record_practical_trade("beta_control_drill", res)
	SmaMindset.adjust(SmaMindset.ensure_state(career), 4.0, -4.0, get_day(), "mindset.trigger.hedge")
	if not _fast_forward_active:
		sound_requested.emit("hedge_exec")
	toast_requested.emit(I18n.t("hedge.toastBeta", {
		"action": I18n.t("hedge.actionShort" if String(res["action"]) == "short" else "hedge.actionCover"),
		"qty": int(res["qty"]),
		"before": "%.2f" % float(res["betaBefore"]),
		"after": "%.2f" % float(res["betaAfter"]),
	}))
	save_game(false)
	state_changed.emit("fund")
	return res


func clear_fund_mkt_hedge() -> Dictionary:
	if exchange == null or not is_fund_active():
		return {"ok": false, "error": "fund.errorNotActive"}
	var exp := fund_exposure_summary()
	var sqty := int(exp.get("mktShortQty", 0))
	if sqty <= 0:
		return {"ok": false, "error": "fund.errorNoShort"}
	return fund_cover(SmaHedgeOps.HEDGE_TICKER, sqty)


func active_hedge_special() -> Dictionary:
	if exchange == null or sandbox_mode or not is_fund_active():
		return {}
	return SmaHedgeOps.active_special_view(fund, get_day(), office)


func hedge_special_cost(event_id: String, choice_id: String) -> float:
	var def := SmaHedgeOps.special_by_id(event_id)
	var syn := String(def.get("synergyItem", ""))
	return SmaHedgeOps.special_cost(event_id, choice_id, syn != "" and SmaOffice.is_owned(office, syn))


func resolve_hedge_special(choice_id: String) -> Dictionary:
	if exchange == null or not is_fund_active():
		return {"ok": false, "error": "fund.errorNotActive"}
	var res := SmaHedgeOps.resolve_special(fund, wallet, choice_id, office, get_day())
	if not bool(res.get("ok", false)):
		last_error = String(res.get("error", "fund.boardroom.errorChoice"))
		order_rejected.emit(last_error)
		return res
	var gained_xp := SmaOffice.scaled_xp(office, int(res.get("xp", 0)))
	if gained_xp > 0:
		academy["xp"] = int(academy.get("xp", 0)) + gained_xp
	res["xpGained"] = gained_xp
	var rep_d := int(res.get("repDelta", 0))
	if rep_d != 0:
		career["reputation"] = maxi(0, int(career.get("reputation", 0)) + rep_d)
	var comp_d := float(res.get("composureDelta", 0.0))
	if comp_d != 0.0:
		SmaMindset.adjust(SmaMindset.ensure_state(career), comp_d, -4.0, get_day(), "mindset.trigger.hedge")
	if not _fast_forward_active:
		sound_requested.emit("fund_event_win")
	toast_requested.emit(I18n.t("hedge.special.toastResolved", {
		"title": I18n.t("hedge.special.%s.title" % String(res["eventId"]), {"ticker": String(res["ticker"])}),
		"xp": gained_xp,
	}))
	save_game(false)
	academy_changed.emit()
	state_changed.emit("fund")
	return res


# ---------------------------------------------------------------------------
# Floor Random Visitors & Interactive Desk Cat (SmaVisitors)
# ---------------------------------------------------------------------------

func active_floor_visitor() -> Dictionary:
	if exchange == null or not started or sandbox_mode or daily_sprint_active:
		return {}
	return SmaVisitors.active_view(office, get_day())


func desk_pet_summary() -> Dictionary:
	return SmaVisitors.pet_view(office, get_day() if exchange != null else 0)


func pet_desk_cat() -> Dictionary:
	if exchange == null or not started:
		return {"ok": false, "error": "game.notStarted"}
	var res := SmaVisitors.pet_cat(office, get_day())
	if not bool(res.get("ok", false)):
		return res
	SmaMindset.adjust(SmaMindset.ensure_state(career),
		float(res["composureDelta"]), float(res["intensityDelta"]), get_day(), "mindset.trigger.pet")
	var gained := SmaOffice.scaled_xp(office, int(res.get("xp", 10)))
	academy["xp"] = int(academy.get("xp", 0)) + gained
	res["xpGained"] = gained
	if not _fast_forward_active:
		sound_requested.emit("cat_purr")
	toast_requested.emit(I18n.t("visitor.pet.toastPet", {
		"mood": int(res["mood"]),
		"xp": gained,
	}))
	save_game(false)
	academy_changed.emit()
	state_changed.emit("office")
	return res


func treat_desk_cat() -> Dictionary:
	if exchange == null or not started:
		return {"ok": false, "error": "game.notStarted"}
	var res := SmaVisitors.treat_cat(office, wallet, get_day())
	if not bool(res.get("ok", false)):
		last_error = String(res.get("error", "wallet.insufficient"))
		order_rejected.emit(last_error)
		return res
	SmaMindset.adjust(SmaMindset.ensure_state(career),
		float(res["composureDelta"]), float(res["intensityDelta"]), get_day(), "mindset.trigger.pet")
	var bchar := String(res.get("bondChar", ""))
	if bchar != "":
		SmaDeskBonds.add_affinity(SmaDeskBonds.ensure_state(career), bchar, int(res.get("bondGain", 3)))
	var gained := SmaOffice.scaled_xp(office, int(res.get("xp", 18)))
	academy["xp"] = int(academy.get("xp", 0)) + gained
	res["xpGained"] = gained
	if not _fast_forward_active:
		sound_requested.emit("cat_purr")
	toast_requested.emit(I18n.t("visitor.pet.toastTreat", {
		"mood": int(res["mood"]),
		"xp": gained,
		"buddy": I18n.t("story.char.%s.name" % bchar) if bchar != "" else "",
	}))
	save_game(false)
	academy_changed.emit()
	state_changed.emit("office")
	return res


func resolve_floor_visitor(choice_id: String) -> Dictionary:
	if exchange == null or not started:
		return {"ok": false, "error": "game.notStarted"}
	var has_vip := SmaOffice.is_owned(office, "vip_lounge")
	var res := SmaVisitors.resolve(office, wallet, choice_id, get_day(), get_career_rank(), has_vip)
	if not bool(res.get("ok", false)):
		last_error = String(res.get("error", "visitor.errorChoice"))
		order_rejected.emit(last_error)
		return res
	var gained := SmaOffice.scaled_xp(office, int(res.get("xp", 18)))
	academy["xp"] = int(academy.get("xp", 0)) + gained
	res["xpGained"] = gained
	var rep_d := int(res.get("rep", 0))
	if rep_d > 0:
		career["reputation"] = maxi(0, int(career.get("reputation", 0)) + rep_d)
	var comp_d := float(res.get("composureDelta", 0.0))
	var inten_d := float(res.get("intensityDelta", 0.0))
	if comp_d != 0.0 or inten_d != 0.0:
		SmaMindset.adjust(SmaMindset.ensure_state(career), comp_d, inten_d, get_day(), "mindset.trigger.visitor")
	var td := SmaChallengeModifiers.trust_delta(fund, float(res.get("trustDelta", 0.0)))
	if td != 0.0 and is_fund_active():
		for cl in fund.get("clients", []):
			if typeof(cl) == TYPE_DICTIONARY:
				cl["trust"] = clampf(float(cl.get("trust", 60.0)) + td, 0.0, 100.0)
	var bg: Dictionary = res.get("bondGains", {})
	if not bg.is_empty():
		var bst := SmaDeskBonds.ensure_state(career)
		for cid_raw in bg.keys():
			SmaDeskBonds.add_affinity(bst, String(cid_raw), int(bg[cid_raw]))
	var vid := String(res["visitorId"])
	if bool(res.get("headline", false)):
		push_headline("headline.kicker.extra",
			"visitor.reporter.headlineTitle",
			"visitor.reporter.headlineBody",
			"milestone", "+%d REP" % rep_d, "career", {"name": display_player_name()})
	elif not _fast_forward_active:
		sound_requested.emit("bond_chime")
	toast_requested.emit(I18n.t("visitor.toastResolved", {
		"name": I18n.t("visitor.%s.name" % vid),
		"xp": gained,
	}))
	save_game(false)
	academy_changed.emit()
	state_changed.emit("office")
	return res


# ---------------------------------------------------------------------------
# 1. IPO Bookbuilding, Roadshow & Lockup Allocation Desk (SmaIpoDesk)
# ---------------------------------------------------------------------------

func active_ipo_offering(with_sector_market: bool = false) -> Dictionary:
	if exchange == null or not started or sandbox_mode or daily_sprint_active:
		return {}
	return SmaIpoDesk.active_view(career, get_day(), get_career_rank(), office,
		exchange.state if with_sector_market else {})


func ipo_history() -> Array:
	var raw: Variant = career.get("ipo", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return []
	return (raw as Dictionary).get("history", [])


func inspect_ipo_roadshow() -> Dictionary:
	if exchange == null or not started:
		return {"ok": false, "error": "game.notStarted"}
	var res := SmaIpoDesk.inspect_roadshow(career)
	if not bool(res.get("ok", false)):
		return res
	var gained := SmaOffice.scaled_xp(office, int(res.get("xp", 16)))
	academy["xp"] = int(academy.get("xp", 0)) + gained
	res["xpGained"] = gained
	if not _fast_forward_active:
		sound_requested.emit("skill_cast")
	toast_requested.emit(I18n.t("ipo.toastRoadshow", {
		"symbol": String(res["symbol"]),
		"signal": I18n.t("ipo.signal." + String(res["signal"])),
		"xp": gained,
	}))
	save_game(false)
	academy_changed.emit()
	state_changed.emit("ipo")
	return res


func subscribe_ipo(tier_id: String) -> Dictionary:
	if exchange == null or not started:
		return {"ok": false, "error": "game.notStarted"}
	if is_career_suspended():
		return _reject_order("wallet.reviewTradingBlocked")
	var res := SmaIpoDesk.subscribe(career, wallet, tier_id, get_day(), get_career_rank(), office)
	if not bool(res.get("ok", false)):
		last_error = String(res.get("error", "wallet.insufficient"))
		order_rejected.emit(last_error)
		return res
	if not _fast_forward_active:
		sound_requested.emit("ipo_bell")
	toast_requested.emit(I18n.t("ipo.toastSubscribed", {
		"symbol": String(res["symbol"]),
		"tier": I18n.t("ipo.tier.%s.title" % tier_id),
		"amount": SmaFormat.money(float(res["deposit"])),
	}))
	save_game(false)
	state_changed.emit("ipo")
	return res


func exit_ipo_position() -> Dictionary:
	if exchange == null or not started:
		return {"ok": false, "error": "game.notStarted"}
	var res := SmaIpoDesk.exit_position(career, wallet, get_day(), false)
	if not bool(res.get("ok", false)):
		last_error = String(res.get("error", "ipo.errorLocked"))
		order_rejected.emit(last_error)
		return res
	var gained := SmaOffice.scaled_xp(office, int(res.get("xp", 24)))
	academy["xp"] = int(academy.get("xp", 0)) + gained
	res["xpGained"] = gained
	var npnl := float(res.get("netPnl", 0.0))
	if npnl > 0.0:
		SmaMindset.adjust(SmaMindset.ensure_state(career), 4.0, 6.0, get_day(), "mindset.trigger.winFlow")
	if not _fast_forward_active:
		sound_requested.emit("mandate_payout" if npnl >= 0.0 else "fill")
	toast_requested.emit(I18n.t("ipo.toastExit", {
		"symbol": String(res["symbol"]),
		"pnl": SmaFormat.signed_money(npnl),
		"xp": gained,
	}))
	save_game(false)
	academy_changed.emit()
	state_changed.emit("ipo")
	return res


# ---------------------------------------------------------------------------
# 2. 1v1 Classmate Duels & Seasonal Championship Cup (SmaDuels)
# ---------------------------------------------------------------------------

func active_rival_duel() -> Dictionary:
	if exchange == null or not started or sandbox_mode or daily_sprint_active:
		return {}
	var init_cash := float(exchange.state["account"].get("initialCash", START_CASH))
	return SmaDuels.live_view(career, exchange.state, get_equity(), init_cash, get_day())


func duel_record_summary() -> Dictionary:
	return SmaDuels.record_summary(career, get_day() if exchange != null else 0)


func start_rival_duel(format_id: String) -> Dictionary:
	if exchange == null or not started or sandbox_mode or daily_sprint_active:
		return {"ok": false, "error": "game.notStarted"}
	if is_career_suspended():
		return _reject_order("wallet.reviewTradingBlocked")
	var init_cash := float(exchange.state["account"].get("initialCash", START_CASH))
	var res := SmaDuels.start_match(career, format_id, exchange.state,
		get_equity(), init_cash, get_day(), get_career_rank())
	if not bool(res.get("ok", false)):
		last_error = String(res.get("error", "duel.errorActive"))
		order_rejected.emit(last_error)
		return res
	if not _fast_forward_active:
		sound_requested.emit("duel_gong")
	toast_requested.emit(I18n.t("duel.toastStarted", {
		"match": I18n.t("duel.format.%s.title" % format_id),
		"days": int(res["days"]),
	}))
	save_game(false)
	state_changed.emit("duel")
	return res


# ---------------------------------------------------------------------------
# 3. 2-Stage Earnings Call Q&A & Intraday Trading Halt Auctions (SmaMicroEvents)
# ---------------------------------------------------------------------------

func active_earnings_qa() -> Dictionary:
	if exchange == null or not started or sandbox_mode or daily_sprint_active:
		return {}
	return SmaMicroEvents.qa_view(career)


func earnings_qa_stats() -> Dictionary:
	var raw: Variant = career.get("microEvents", {})
	var d: Dictionary = raw if typeof(raw) == TYPE_DICTIONARY else SmaMicroEvents.create_state()
	return {
		"solved": (d.get("qaSolved", []) as Array).size(),
		"total": SmaMicroEvents.EARNINGS_QA.size(),
		"hits": int(d.get("qaHits", 0)),
		"attempts": int(d.get("qaTotal", 0)),
	}


func ask_earnings_qa(question_id: String) -> Dictionary:
	if exchange == null or not started:
		return {"ok": false, "error": "game.notStarted"}
	var res := SmaMicroEvents.ask_qa_question(career, question_id)
	if not bool(res.get("ok", false)):
		return res
	var gained := SmaOffice.scaled_xp(office, int(res.get("xp", 8)))
	academy["xp"] = int(academy.get("xp", 0)) + gained
	res["xpGained"] = gained
	if not _fast_forward_active:
		sound_requested.emit("skill_cast" if bool(res["sharp"]) else "story")
	save_game(false)
	academy_changed.emit()
	state_changed.emit("micro")
	return res


func answer_earnings_qa(call_id: String) -> Dictionary:
	if exchange == null or not started:
		return {"ok": false, "error": "game.notStarted"}
	var res := SmaMicroEvents.answer_qa_call(career, wallet, call_id, get_day())
	if not bool(res.get("ok", false)):
		return res
	var gained := SmaOffice.scaled_xp(office, int(res.get("xp", 20)))
	academy["xp"] = int(academy.get("xp", 0)) + gained
	res["xpGained"] = gained
	var cd := float(res.get("composureDelta", 0.0))
	if cd != 0.0:
		SmaMindset.adjust(SmaMindset.ensure_state(career), cd, 0.0, get_day(),
			"mindset.trigger.winFlow" if cd > 0.0 else "mindset.trigger.lossStreak")
	if bool(res.get("hit", false)):
		var db := SmaDeskBonds.ensure_state(career)
		SmaDeskBonds.add_affinity(db, "chen_xi", 3)
		SmaDeskBonds.add_affinity(db, "lin_lan", 2)
	if not _fast_forward_active:
		sound_requested.emit("quiz_pass" if bool(res.get("hit", false)) else "quiz_fail")
	toast_requested.emit(I18n.t("micro.qa.toastResult", {
		"ticker": String(res["ticker"]),
		"verdict": I18n.t("micro.qa.verdictHit" if bool(res["hit"]) else (
			"micro.qa.verdictHedge" if call_id == "hedge" else "micro.qa.verdictMiss")),
		"payout": SmaFormat.money(float(res["payout"])),
		"xp": gained,
	}))
	save_game(false)
	academy_changed.emit()
	state_changed.emit("micro")
	return res


func active_halt_auction() -> Dictionary:
	if exchange == null or not started or sandbox_mode or daily_sprint_active:
		return {}
	return SmaMicroEvents.halt_view(career, get_day())


func resolve_halt_auction(choice_id: String) -> Dictionary:
	if exchange == null or not started:
		return {"ok": false, "error": "game.notStarted"}
	var seed_str := String(exchange.state.get("seed", DEFAULT_SEED))
	var res := SmaMicroEvents.resolve_halt(career, wallet, choice_id, get_day(), seed_str, active_market_theme())
	if not bool(res.get("ok", false)):
		last_error = String(res.get("error", "wallet.insufficient"))
		order_rejected.emit(last_error)
		return res
	var reopen := exchange.reopen_trading(String(res["ticker"]), float(res["multiplier"]))
	if not reopen.is_empty():
		res["clearPrice"] = reopen["offer"]
		res["gapPct"] = reopen["pct"]
		exchange.record_equity_snapshot()
	var gained := SmaOffice.scaled_xp(office, int(res.get("xp", 22)))
	academy["xp"] = int(academy.get("xp", 0)) + gained
	res["xpGained"] = gained
	var rep_d := int(res.get("rep", 0))
	if rep_d > 0:
		career["reputation"] = maxi(0, int(career.get("reputation", 0)) + rep_d)
	var gap_pct := float(res["gapPct"])
	push_headline("headline.kicker.auction",
		"micro.halt.headlineTitle",
		"micro.halt.headlineBody",
		"bull" if gap_pct >= 0.0 else "crisis",
		"%s %s" % [String(res["ticker"]), SmaFormat.pct(gap_pct, 1)],
		"news", {
			"ticker": String(res["ticker"]),
			"price": SmaFormat.money(float(res["clearPrice"])),
			"gap": SmaFormat.pct(gap_pct, 1),
			"pnl": SmaFormat.signed_money(float(res["netPnl"])),
		}, "auction_chime")
	save_game(false)
	academy_changed.emit()
	state_changed.emit("micro")
	return res


func protagonist_origin() -> String:
	return career.protagonist.originId


func has_modifier(id: String) -> bool:
	return id in career.get("activeModifiers", [])


func current_preset_id() -> String:
	return String(career.get("presetId", "standard"))


func is_cutscene_active() -> bool:
	return not film_id.is_empty()


func play_cutscene(id: String, on_finished_tag := "") -> void:
	if is_cutscene_active() or (id not in SmaProtagonist.FILMS and id not in ["chapter_1","chapter_2","chapter_3","chapter_4","chapter_5"]):
		return
	film_id = id
	_film_tag = on_finished_tag
	if DisplayServer.get_name() == "headless" and not preview_films:
		dismiss_cutscene(true)
	else:
		film_changed.emit(id)


func skip_cutscene() -> void:
	dismiss_cutscene(true)


func dismiss_cutscene(skipped := false) -> void:
	if not is_cutscene_active():
		return
	var id := film_id
	var tag := _film_tag
	film_id = ""
	_film_tag = ""
	film_changed.emit("")
	if tag == "replay":
		return
	if id in SmaProtagonist.FILMS:
		if id not in career.protagonist.cutscenesSeen:
			career.protagonist.cutscenesSeen.append(id)
		if id not in legacy.unlockedCutscenes:
			legacy.unlockedCutscenes.append(id)
			_save_legacy()
		state_changed.emit("gallery")
	if tag == "first_card" and not skipped:
		play_cutscene("chapter_1", "opening")
		return
	if tag in ["first_card", "opening"]:
		narrative.handle_event("game_new", {})
	if started and not sandbox_mode:
		save_game(false)


func quest_snapshot() -> Dictionary:
	var s := ending_snapshot()
	s.merge(career.quests.facts,true)
	var d:Dictionary = career.get("duels",{})
	s.merge({"seen":narrative.seen,"receipt":not intro.get("receipt",{}).is_empty(),
		"tradeCount":get_trade_count(),"unitsDone":SmaAcademy.overall_progress(academy).completed,
		"licensesCount":academy.get("licenses",{}).size(),"studioStaffCount":office_staff().size(),
		"mandateActive":is_mandate_active(),"u32":is_unit_complete("u32"),
		"duelsDone":int(d.get("wins",0))+int(d.get("losses",0))+int(d.get("draws",0)),
		"reportsCount":career.quests.reports.size(),"journal":not journal_entries().is_empty(),
		"challengeDone":not challenges.get("completed",[]).is_empty()})
	for ticker in exchange.state.account.positions:
		if exchange.state.companies.get(ticker,{}).get("company",{}).get("sector") in ["energy","materials","industrials","consumer_cyclical"]:
			s.cyclical = true
	return s


func record_research(ticker := "") -> void:
	if not _milestone_career():
		return
	if ticker=="":
		career.quests.facts.macroViewed = true
	elif ticker not in career.quests.reports:
		career.quests.reports.append(ticker)
	sync_quests()


func sync_quests(migrate := false) -> void:
	if not _milestone_career() or narrative.replay_mode:
		return
	var result := SmaQuests.evaluate(career.quests,quest_snapshot())
	career.quests = result.state
	if result.state.sideQuests.sq_lin_lan.status=="completed":
		narrative.set_flag("lin_lan_truth_unlocked",true)
	if migrate:
		for n in range(1,career.quests.currentChapter+1):
			if n not in career.quests.announcedChapters:
				career.quests.announcedChapters.append(n)
		return
	for key in result.newSteps + result.completedSideQuests:
		var side:bool = key in SmaQuests.SIDE_QUESTS
		var xp := 35 if side else 10
		var cash := 45 if side else 15
		if side:
			SmaDeskBonds.add_affinity(career.bonds,key.trim_prefix("sq_"),22)
		if SmaAcademy.award_xp(academy,"quest:"+key,xp)==0:
			continue
		SmaWallet.credit(wallet,cash,"quest",get_day())
		toast_requested.emit(I18n.t("quests.reward",{"task":I18n.t("quests.%s"%key),"cash":cash,"xp":xp}))


func offer_chapter() -> void:
	if not _milestone_career() or _story_pause or _fast_forward_active or _settling_session or is_cutscene_active():
		return
	var q:Dictionary = career.quests
	for n in range(2,q.currentChapter+1):
		if n not in q.announcedChapters:
			q.announcedChapters.append(n)
			play_cutscene("chapter_"+str(n))
			return


func _bridge_stories() -> void:
	if not _milestone_career() or narrative.seen.has("epilogue"):
		return
	if get_day()>=FIRST_MANDATE_DAY or is_mandate_active():
		narrative.handle_event("story_ch1_wang_enters")
	if not completed_mandate_clients().is_empty() or not office_staff().is_empty() or is_fund_active() or career.quests.currentChapter>=3:
		narrative.handle_event("story_ch2_old_fund_rumor")
	if is_fund_active() or career.quests.currentChapter>=3:
		narrative.handle_event("story_ch3_protagonist_past")
	if not narrative.seen.has("black_friday") and ((is_fund_active() and get_day()>=34) or career.quests.currentChapter>=4):
		narrative.handle_event("story_ch3_storm_gathering")


func is_black_friday_complete() -> bool:
	return SmaBlackFriday.is_complete(black_friday)


func story_bond_rank(id:String) -> int:
	return SmaDeskBonds.rank(career.bonds,id)


func can_request_finale() -> bool:
	if not _milestone_career() or narrative.is_active() or is_cutscene_active():
		return false
	for id in ["graduation","graduation_unfunded","epilogue"]:
		if narrative.seen.has(id):
			return false
	if narrative.seen.has("black_friday"):
		return is_black_friday_complete()
	return not is_fund_active() and get_day()>=55 and get_career_rank()>=5


func request_finale() -> void:
	if can_request_finale():
		narrative.set_flag("requestFinale",true)
		narrative.handle_event("unit_completed")
		narrative.flags.erase("requestFinale")


func is_ending_film() -> bool:
	return _film_tag=="credits"


func quant_unlocked() -> bool:
	return sandbox_mode or is_unit_complete("u16") or get_day() >= 10


func floor_director_state(reaction := {}) -> Dictionary:
	if not started or exchange == null or narrative == null:
		return {}
	var day := get_day()
	var session := "%s/%d" % [exchange.get_instance_id(),day]
	if session != _floor_session:
		floor_skits_seen.clear()
		_floor_session = session
	var rivals := {}
	for row in rival_leaderboard():
		rivals[row.id] = row
	var mm := mandate_metrics() if is_mandate_active() else {}
	var flags := narrative.flags
	var staff := []
	for worker in office_staff():
		var role: String = worker.get("id",worker.get("role",""))
		if role not in staff: staff.append(role)
	var bonds := {}
	var stored := SmaDeskBonds.ensure_state(career)
	var ctx := bond_context()
	for spec in SmaDeskBonds.CHARACTERS:
		bonds[spec.id] = {"storyUnlocked":SmaDeskBonds.can_launch_story(stored,spec.id,ctx),
			"storyDone":SmaDeskBonds.is_story_completed(stored,spec.id),
			"talkCooldown":SmaDeskBonds.talk_cooldown_remaining(stored,spec.id,day),
			"quoteKey":SmaDeskBonds.contextual_quote(spec.id,ctx,stored.talkCount.get(spec.id,0))}
	var macro := macro_snapshot()
	var seed_text := str(exchange.state.seed)
	var macro_day: bool = macro.get("regime")!=SmaMacro.snapshot(maxi(day-1,0),seed_text,SmaPresets.modifier(exchange.state,"rateOffset")).regime or active_market_event().get("kind")=="fomc"
	var next_rate := -1
	for event in SmaMacro.calendar(day,seed_text,0,6,SmaPresets.modifier(exchange.state,"rateOffset")):
		if event.day==day and event.type in ["cpi","centralBank"]: macro_day = true
		if event.type=="centralBank" and event.day>=day and next_rate<0: next_rate=event.day-day
	var cash_pct := 100.0*get_cash()/maxf(get_equity(),1)
	var redemption := false
	for client in fund.get("clients",[]):
		if client.get("request") != null: redemption=true
	for request in fund.get("redemptions",[]):
		if request.get("status","pending")=="pending": redemption=true
	var running := 0
	for bot in SmaBotController.stored(self).get("bots",[]):
		if not bot.get("paused",false): running+=1
	var q:Dictionary = career.quests
	var mood:Dictionary = career.get("mindset",{})
	var gu:Dictionary = rivals.gu_yan
	var event_pnl := float(reaction.get("pnl",0))
	var gap := float(rivals.player.equity)-float(gu.equity)
	var cue := ""
	if not narrative.queue.is_empty():
		var nodes:Dictionary = narrative.stories.get(narrative.queue.front(),{}).get("nodes",{})
		for node in nodes.values():
			cue = narrative.speaker_lookup.get(localize(node.get("speaker","")),"")
			if cue!="": break
	return SmaFloorDirector.direct({"day":day,"chapter":q.currentChapter,"side":q.sideQuests,
		"equity":get_equity(),"rivals":rivals,"bonds":bonds,"index":market_index_change(),"cash":cash_pct,
		"mood":mood.get("state","calm"),"discipline":mood.get("winStreak",0)>1,
		"ath":rivals.player.returnPct>0 and rivals.player.todayPct>0 and exchange.state.account.equityHistory.all(func(pt): return pt.equity<rivals.player.equity),
		"duel":not active_rival_duel().is_empty(),"weight":studio_concentration().weight*100,
		"call":_current_call_id()!="","reflecting":office_rival_reflecting(),"bear":office_bear_pressure(),
		"overtook":gap>=0 and gap<event_pnl,"mandateDD":mm.get("drawdownPct",0),"mandateReturn":mm.get("returnPct",0),
		"client":is_mandate_active() or opening_mandate_available() or narrative.seen.has("ch1_wang_enters") or "ch1_wang_enters" in narrative.queue,
		"redemption":redemption,"fundDD":fund_metrics().get("maxDrawdownPct",0) if is_fund_active() else 0,
		"macro":macro,"macroDay":macro_day or next_rate==1,"nextRate":next_rate,"flags":flags,
		"cueActor":cue,"eve":narrative.seen.has("ch3_storm_gathering") or black_friday_active,
		"complete":is_black_friday_complete(),"celebrate":flags.get("floorStormDay",-1)==day,
		"bots":running,"unlocked":quant_unlocked(),"skills":ready_staff_skills(),"staff":staff,"trophy":office_new_trophy(),"presetId":current_preset_id()},reaction)


func floor_actor_profile(id: String) -> Dictionary:
	var state := floor_director_state()
	var actor: Dictionary = state.get("actors",{}).get(id,{})
	if actor.is_empty() and SmaFloorDirector.CAST.has(id):
		state.chapter = 5
		state.complete = true
		state.day = maxi(1,get_day())
		actor = SmaFloorDirector.direct(state).actors[id]
	if not actor.is_empty():
		for row in desk_bond_rows():
			if row.id==id:
				actor.bond=row
		actor.context = state.duplicate()
		actor.context.erase("actors")
	return actor


func cast_floor_specialist_skill(role_id: String) -> Dictionary:
	if role_id not in ready_staff_skills():
		return {"ok":false,"days":staff_skill_cooldown(role_id)}
	return activate_staff_skill(role_id)


func next_player_guidance() -> Dictionary:
	if not started or exchange==null:
		return {"title":I18n.t("floor.line.bell"),"target":"trade","button":I18n.t("nav.trade")}
	if _current_call_id()!="" or is_career_suspended():
		var dest := "career" if is_career_suspended() else "portfolio"
		return {"title":I18n.t("floor.review"),"target":dest,"button":I18n.t("nav."+dest)}
	if not narrative.is_active() and not is_cutscene_active() and not sandbox_mode:
		if not narrative.queue.is_empty():
			var id:String=narrative.queue.front()
			return {"title":localize(narrative.stories[id].title),"target":"story","story":id,"button":I18n.t("floor.read")}
		var bonds:=SmaDeskBonds.ensure_state(career)
		var ctx:=bond_context()
		for spec in SmaDeskBonds.CHARACTERS:
			if not SmaDeskBonds.is_story_completed(bonds,spec.id) and SmaDeskBonds.can_launch_story(bonds,spec.id,ctx):
				return {"title":localize(narrative.stories[spec.storyId].title),"target":"story","bond":spec.id,"button":I18n.t("floor.read")}
	if black_friday_unlocked() and not is_black_friday_complete():
		return {"title":I18n.t("cg.sub4"),"target":"black_friday","button":I18n.t("bf.start" if black_friday.is_empty() else "bf.resume")}
	if has_opening_desk() and get_day()<FIRST_MANDATE_DAY:
		var task:=_desk_objective()
		if task.target=="dashboard":
			task.target="earnings"
			task.button=I18n.t("nav.earnings")
		return task
	if opening_mandate_available() or is_mandate_active():
		return {"title":I18n.t("quests.ch2_deliver_mandate" if is_mandate_active() else "quests.ch2_sign_wang"),
			"target":"dashboard","mandate":true,"button":I18n.t("floor.client")}
	var q:Dictionary=career.quests
	if q.currentChapter<=4 and not sandbox_mode:
		for key in SmaQuests.MAIN_CHAPTERS[q.currentChapter-1]:
			if key not in q.claimedMainSteps:
				var target:String={"ch1_first_fill":"trade","ch1_apla_preview":"earnings","ch1_desk_standing":"trade",
					"ch2_build_studio":"fund","ch3_launch_fund":"fund","ch3_client_pledge":"fund","ch3_weather_shift":"portfolio"}.get(key,"story")
				return {"title":I18n.t("quests."+key),"target":target,"button":I18n.t("nav."+target)}
	var target:="quant" if quant_unlocked() else "trade"
	return {"title":I18n.t("floor.explore" if target=="quant" else "floor.line.bell"),"target":target,"button":I18n.t("nav."+target)}


func link_quant_bot_to_fund(bot_id:int,enabled:bool) -> bool:
	return SmaBotController.link(self,bot_id,enabled)


func upgrade_quant_budget(bot_id:int) -> void:
	var store:=_quant_bots_store()
	for bot in store.bots:
		if bot.id==bot_id and bot.level==3 and bot.budget<60000:
			bot.budget=60000
			_save_quant_bots_store(store)
			save_game(false)
			state_changed.emit("quant_bots")


func quant_recommend_tickers(strategy:String,limit:=3) -> Array:
	return SmaQuant.recommend_targets(exchange.state,strategy,limit)


func quant_grade_draft(ticker:String,strategy:String,stop:=6.0,direction:="long",pair:="",params:={}) -> Dictionary:
	var firms:Dictionary=exchange.state.companies
	if not firms.has(ticker) or firms[ticker].get("delisted",false):
		return {"ok":false,"error":"bots.errorTicker"}
	var peer:Array=[]
	if strategy=="pairs_spread":
		if ticker==pair or not firms.has(pair) or firms[pair].get("delisted",false):
			return {"ok":false,"error":"bots.errorPair"}
		peer=firms[pair].series.daily
	return SmaQuant.chip_preview(firms[ticker].series.daily,peer,strategy,stop,direction,params,exchange.fee_bps)


func open_trade_for(ticker: String, book: String = "personal") -> void:
	active_trade_book = book
	select_ticker(ticker)
	trade_book_requested.emit(ticker)


func _institutional_fill(book: String, raw: Dictionary, realized := 0.0) -> void:
	raw.time = SmaCalendar.session_clock(exchange.state.second)
	var fill := raw.duplicate()
	fill.book = book
	fill.action = {"buy":"openLong","sell":"closeLong","short":"openShort","cover":"closeShort"}[fill.side]
	fill.realized = raw.get("realized",realized)
	fill.stopTriggered = raw.get("stopTriggered",false)
	if not is_fast_forwarding():
		sound_requested.emit("fill")
		if fill.stopTriggered: sound_requested.emit("stop_shield")
		elif fill.realized >= 500: sound_requested.emit("peak_profit")
	institutional_trade_filled.emit(fill)


func institutional_quotes(book: String, ticker: String) -> Dictionary:
	var quotes := fund_quotes()
	if book == "mandate" and quotes.has(ticker):
		var q: Dictionary = quotes[ticker].duplicate()
		q.locked = market_lock_info(ticker).get("locked",false)
		q.executionImprovementPct = office_perks().executionImprovementPct
		q.feeDiscount = SmaStaffSkills.operations_discount(fund,get_day())
		quotes[ticker] = q
	return quotes


func submit_institutional_order(book: String, params: Dictionary) -> Dictionary:
	if sandbox_mode or daily_sprint_active or is_career_suspended() or book not in ["mandate","fund"]:
		return _reject_order("wallet.reviewTradingBlocked")
	var tk := str(params.get("ticker","")).to_upper()
	if params.get("type") == "market":
		var qty := int(params.get("qty",0))
		if book == "mandate":
			if params.side == "buy": return mandate_buy(tk,qty)
			if params.side == "sell": return mandate_sell(tk,qty)
		else:
			match params.side:
				"buy": return fund_buy(tk,qty)
				"sell": return fund_sell(tk,qty)
				"short": return fund_short(tk,qty)
				"cover": return fund_cover(tk,qty)
		return _reject_order("desk22.invalid")
	var quotes := institutional_quotes(book,tk)
	var result := SmaMandate.submit_pending_order(mandate,quotes,params,get_day()) if book == "mandate" \
		else SmaFund.submit_pending_order(fund,quotes,params,get_day())
	if not result.ok:
		return _reject_order(result.error)
	_process_institutional_orders()
	save_game(false)
	state_changed.emit(book)
	return result


func cancel_institutional_order(book: String, id: String) -> void:
	if book not in ["mandate","fund"]: return
	if SmaInstitutionalOrders.cancel(fund if book=="fund" else mandate,id):
		save_game(false)
		state_changed.emit(book)


func _process_institutional_orders() -> void:
	if sandbox_mode or daily_sprint_active or is_career_suspended(): return
	for book in ["mandate","fund"]:
		var ledger := mandate if book=="mandate" else fund
		if ledger.get("status")!="active": continue
		var triggered := false
		for order in ledger.get("pendingOrders",[]):
			var cs: Dictionary = exchange.state.companies.get(order.ticker,{})
			if cs.is_empty() or cs.get("delisted",false) or SmaInstitutionalOrders.crossed(order,exchange.quote(order.ticker)):
				triggered = true
				break
		if not triggered: continue
		var quotes := fund_quotes()
		if book=="mandate":
			var improvement: float = office_perks().executionImprovementPct
			for order in ledger.pendingOrders:
				var tk: String = order.ticker
				if quotes.has(tk):
					var q: Dictionary = quotes[tk].duplicate()
					q.locked = market_lock_info(tk).get("locked",false)
					q.executionImprovementPct = improvement
					q.feeDiscount = SmaStaffSkills.operations_discount(fund,get_day())
					quotes[tk] = q
		var events := SmaInstitutionalOrders.process(ledger,quotes,get_day(),book=="mandate")
		for event in events:
			if event.ok:
				_institutional_fill(book,event.trade)
				_mark_jump_event("orderFill",{"ticker":event.order.ticker})
			else:
				toast_requested.emit(I18n.t("desk22.cancelled",{"ticker":event.order.ticker,"reason":I18n.t(event.error)}))
		if not events.is_empty() and not is_fast_forwarding():
			state_changed.emit(book)


func origin_traits() -> Dictionary:
	return SmaProtagonist.origin_traits(protagonist_origin())


# Derive modifiers from the canonical IDs on each load. Never compound saved fees.
func _apply_run_rules() -> void:
	var rules := SmaPresets.apply_modifiers(SmaPresets.rules(current_preset_id()), career.get("activeModifiers", []))
	var traits := origin_traits()
	exchange.state.presetMutators = rules
	exchange.fee_bps = rules.feeBps * traits.commissionMult
	if rules.rateOffset != 0.0:
		exchange._refresh_session_drifts()
	for ledger in [fund,mandate]:
		ledger.presetMutators = rules
	if rules.get("forbidLeverage", false):
		fund.leverageEnabled = false
		fund.leverageLimit = 1.0
	fund.cooldownReduction = traits.cooldownReduction
	office.xpMult = rules.xpMult
	academy.xpMult = rules.xpMult
	academy.academyXpMult = traits.academyXpMult
	academy.reviewXpMult = traits.reviewXpMult


func review_last_close() -> void:
	var review := last_stock_close_review
	if sandbox_mode or daily_sprint_active or review.is_empty() or exchange==null \
			or review.get("exchangeId")!=exchange.get_instance_id() or review.get("exitDay")!=get_day():
		return
	if SmaAcademy.award_xp(academy,"review:"+str(review.orderId),5)>0:
		academy_changed.emit()
		save_game(false)


# ---------------------------------------------------------------------------
# Season 2: Farview Partner Arc (Days 50+)
# ---------------------------------------------------------------------------

func season_two_view() -> Dictionary:
	if career.is_empty() or exchange == null:
		return SmaSeasonTwo.create_state()
	return SmaSeasonTwo.live_view(career, get_day())


func start_season2_rival_duel() -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "s2.err.duelActive"}
	var metric := float(fund_metrics().get("navPerUnit", 1.0)) * 100000.0 if is_fund_active() else get_equity()
	var res := SmaSeasonTwo.start_rival_duel(career, get_day(), metric, exchange.state)
	if res.get("ok", false):
		sound_requested.emit("duel_gong")
		toast_requested.emit(I18n.t("s2.toast.duelStarted"))
		state_changed.emit("season2")
		save_game(false)
	return res


func answer_season2_pitch(choice_id: String) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "s2.err.pitchInactive"}
	var res := SmaSeasonTwo.answer_pitch(career, choice_id, fund, wallet, get_day())
	if res.get("ok", false):
		sound_requested.emit("stamp_slam" if bool(res.get("done", false)) else "card_flip")
		if bool(res.get("done", false)) and bool(res.get("won", false)):
			celebrate_day = get_day()
			sound_requested.emit("award_fanfare")
			toast_requested.emit(I18n.t("s2.toast.pitchWon"))
		state_changed.emit("season2")
		save_game(false)
	return res


func resolve_season2_attack(response_id: String) -> Dictionary:
	if exchange == null:
		return {"ok": false, "error": "s2.err.attackUnavailable"}
	var positive := float(fund_metrics().get("navPerUnit", 1.0)) >= 1.0 if is_fund_active() else get_equity() >= get_initial_cash()
	var res := SmaSeasonTwo.resolve_attack(career, response_id, fund, wallet, get_day(), positive)
	if res.get("ok", false):
		var st := SmaSeasonTwo.ensure_state(career)
		st["apexCompleted"] = true
		celebrate_day = get_day()
		sound_requested.emit("stamp_slam")
		toast_requested.emit(I18n.t("s2.toast.attackResolved"))
		if narrative != null and _milestone_career():
			narrative.handle_event("story_s2_apex_summit")
		state_changed.emit("season2")
		save_game(false)
	return res
