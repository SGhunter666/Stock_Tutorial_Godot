extends "res://tests/test_base.gd"

const I18N_SCRIPT := preload("res://app/i18n.gd")
const AUDIO_SCRIPT := preload("res://app/audio.gd")


func run() -> void:
	describe("default-locale")
	for code: String in ["zh_CN", "zh_SG", "zh-Hans", "zh_TW", "ZH-cn"]:
		eq(I18N_SCRIPT.detect_default_locale(code), "zh_CN", "Chinese system locale: " + code)
	for code: String in ["en_US", "ja_JP", ""]:
		eq(I18N_SCRIPT.detect_default_locale(code), "en", "English fallback: " + code)

	describe("steam-bridge")
	var names := SmaPlatformBridge.achievement_api_names()
	eq(names.size(), 30, "maps all 30 academy achievements")
	for row: Dictionary in SmaAcademy.ACHIEVEMENTS:
		var id: String = row["id"]
		if row.get("localOnly", false):
			check(not names.has(id), id + " is stored in the career only")
			continue
		eq(names.get(id), "ACH_" + id.to_upper(), id + " has a stable Steam API name")
	var bridge := SmaPlatformBridge.new()
	eq(bridge.preferred_locale(), "", "an unavailable Steam client leaves locale selection to the OS")
	eq(SmaPlatformBridge.map_steam_language(""), "", "empty Steam language falls back to OS locale")
	eq(SmaPlatformBridge.map_steam_language("schinese"), "zh_CN", "Simplified Chinese Steam language maps to zh_CN")
	eq(SmaPlatformBridge.map_steam_language("tchinese"), "zh_CN", "Traditional Chinese Steam language maps to zh_CN")
	eq(SmaPlatformBridge.map_steam_language("english"), "en", "English Steam language maps to en")
	eq(SmaPlatformBridge.map_steam_language("japanese"), "en", "other Steam languages map to en")
	bridge.unlock_achievement("firstTrade")
	bridge.sync_achievements(names.keys())
	check(bridge._pending.is_empty(), "a missing Steam client queues no work")
	bridge.free()

	describe("audio")
	eq(AUDIO_SCRIPT.resolve_mood(false, true, false, false, "trade"), "ambient", "modern theme mood")
	eq(AUDIO_SCRIPT.resolve_mood(true, true, false, true, "trade"), "pixel_crisis", "crisis mood")
	eq(AUDIO_SCRIPT.resolve_mood(true, false, true, false, "settings"), "pixel_title", "title mood")
	eq(AUDIO_SCRIPT.resolve_mood(true, true, false, false, "trade"), "pixel_session", "session mood")
	for mood: String in AUDIO_SCRIPT.SCORES:
		var duration: float = AUDIO_SCRIPT.music_duration(mood)
		if mood == "pixel_duel":
			approx(duration, 31.2, 0.001, "sixteen 1.95 second bars")
		else:
			check(duration >= 32.0 and duration <= 52.0, mood + " has a full-length loop")
	var audio := AUDIO_SCRIPT.new()
	audio.apply_settings({"muted": true, "musicVolume": 0.0})
	audio.set_music_mood("ambient")
	check(audio._bgm_cache.is_empty(), "headless audio does not synthesize music")
	audio.free()
