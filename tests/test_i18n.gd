extends "res://tests/test_base.gd"

const ZH_PATH := "res://locales/zh_CN.json"
const EN_PATH := "res://locales/en.json"


func _load(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	check(file != null, "locale file exists: %s" % path)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	check(typeof(parsed) == TYPE_DICTIONARY, "locale file parses: %s" % path)
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _has_unsafe_glyph(value: Variant) -> bool:
	if value is String:
		for index in value.length():
			var code: int = value.unicode_at(index)
			if code > 0xFFFF or code == 0xFE0F or code == 0x26A0:
				return true
	elif value is Dictionary or value is Array:
		var children: Array = value.values() if value is Dictionary else value
		for child in children:
			if _has_unsafe_glyph(child):
				return true
	return false


func run() -> void:
	describe("i18n-parity")
	var zh := _load(ZH_PATH)
	var en := _load(EN_PATH)
	var missing_in_en: Array[String] = []
	var missing_in_zh: Array[String] = []
	for key in zh.keys():
		if not en.has(key):
			missing_in_en.append(String(key))
	for key in en.keys():
		if not zh.has(key):
			missing_in_zh.append(String(key))
	check(missing_in_en.is_empty(), "keys missing in English: %s" % str(missing_in_en))
	check(missing_in_zh.is_empty(), "keys missing in Chinese: %s" % str(missing_in_zh))
	ge(float(zh.size()), 100.0, "dictionary covers the whole interface")

	describe("i18n-content")
	for key in zh.keys():
		check(str(zh[key]) != "", "zh value is not empty: %s" % key)
	for key in en.keys():
		check(str(en[key]) != "", "en value is not empty: %s" % key)
	check(zh.has("error.order.insufficientMargin"), "error keys are present")
	check(zh.has("sector.technology"), "sector keys are present")
	check(zh.has("story.seen"), "story keys are present")

	describe("i18n-pixel-glyphs")
	var tables := {"zh_CN": zh, "en": en}
	var required_chars := {}
	for lang in tables:
		var table: Dictionary = tables[lang]
		var unsafe_keys: Array[String] = []
		for key in table:
			if _has_unsafe_glyph(table[key]):
				unsafe_keys.append(String(key))
			if table[key] is String:
				var text: String = table[key]
				for idx in text.length():
					var cp: int = text.unicode_at(idx)
					if (cp >= 0x0020 and cp <= 0x007E) or (cp >= 0x4E00 and cp <= 0x9FFF) \
							or (cp >= 0x3000 and cp <= 0x303F):
						required_chars[cp] = true
		check(unsafe_keys.is_empty(), "%s contains unsupported glyphs: %s" % [lang, unsafe_keys])

	describe("i18n-subset-font-coverage")
	for font_path in [
		"res://assets/fonts/fusion-pixel-12px-proportional-zh_hans.ttf",
		"res://assets/fonts/fusion-pixel-10px-proportional-zh_hans.ttf",
	]:
		var file := FileAccess.open(font_path, FileAccess.READ)
		check(file != null, "bundled pixel font exists: %s" % font_path)
		if file == null:
			continue
		check(file.get_length() < 2600000, "bundled pixel font stays subsetted under 2.6 MB: %s" % font_path)
		var font := load(font_path) as FontFile
		check(font != null, "bundled pixel font loads cleanly: %s" % font_path)
		if font == null:
			continue
		var missing := 0
		for cp in required_chars.keys():
			if not font.has_char(int(cp)):
				missing += 1
		eq(missing, 0, "subsetted pixel font covers all ASCII/CJK locale chars: %s" % font_path)
