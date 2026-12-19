extends "res://tests/test_base.gd"

const AudioScript := preload("res://app/audio.gd")


func run() -> void:
	describe("v2.8 final polish: pixel_apex BGM, Tier 4 penthouse, poster honors & glyphs")

	# 1. pixel_apex BGM score synthesis & mood routing.
	check(AudioScript.SCORES.has("pixel_apex"), "pixel_apex score registered")
	var bar: Dictionary = AudioScript.music_bar("pixel_apex", 0)
	check(not bar.is_empty(), "pixel_apex bar 0 synthesizable")
	eq(AudioScript.resolve_mood(true, true, false, false, "fund", false, true), "pixel_apex",
		"Season 2 active on fund routes to pixel_apex")
	eq(AudioScript.resolve_mood(true, true, false, false, "fund", false, false), "pixel_session",
		"standard fund without Season 2 remains pixel_session")
	eq(AudioScript.resolve_mood(true, true, false, true, "fund", false, true), "pixel_crisis",
		"crisis overrides pixel_apex")

	# 2. All v2.8 new locale keys parity + Fusion Pixel 10px/12px font glyph coverage.
	var zh: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://locales/zh_CN.json"))
	var en: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://locales/en.json"))
	eq(zh.size(), en.size(), "v2.8 locale key parity")
	var v28_keys := [
		"earnings.coach", "macroPage.coach", "options.coach", "options.coachLocked",
		"futures.coach", "futures.coachLocked", "news.coach", "history.coach",
		"replay.coach", "pixelOffice.tier4", "trade.chartRulerToggle",
	]
	for px in [10, 12]:
		var font := load("res://assets/fonts/fusion-pixel-%dpx-proportional-zh_hans.ttf" % px) as FontFile
		for key in v28_keys:
			check(zh.has(key) and en.has(key), "key exists: " + key)
			for c in String(zh[key]) + String(en[key]):
				var code: int = c.unicode_at(0)
				check(code < 65536 and code not in [0xfe0f, 0x26a0, 0x26a1] and font.has_char(code),
					"glyph ok %s '%s'" % [key, c])
