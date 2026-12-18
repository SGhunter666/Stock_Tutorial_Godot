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
			if code > 0xFFFF or code == 0xFE0F or code == 0x26A0 or code == 0x26A1:
				return true
	elif value is Dictionary or value is Array:
		var children: Array = value.values() if value is Dictionary else value
		for child in children:
			if _has_unsafe_glyph(child):
				return true
	return false


func _scan_keys(path: String, pattern: RegEx, zh: Dictionary, en: Dictionary, missing: Array[String]) -> void:
	for folder in DirAccess.get_directories_at(path):
		_scan_keys(path.path_join(folder), pattern, zh, en, missing)
	for file in DirAccess.get_files_at(path):
		if not file.ends_with(".gd"):
			continue
		var source_file := path.path_join(file)
		var lines := FileAccess.get_file_as_string(source_file).split("\n")
		for index in lines.size():
			for hit in pattern.search_all(lines[index]):
				var error_code := not hit.get_string("error").is_empty()
				for group in ["key", "alternative"]:
					var key := hit.get_string(group)
					if key.is_empty() or "%" in key or key.ends_with("."):
						continue
					if zh.has(key) and en.has(key):
						continue
					# The trade entry points also accept legacy codes without the error. prefix.
					if error_code and zh.has("error." + key) and en.has("error." + key):
						continue
					missing.append("%s:%d: %s" % [source_file, index + 1, key])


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

	describe("i18n-code-keys")
	var pattern := RegEx.new()
	pattern.compile(r'(?:(?<error>"error"\s*:\s*|\blast_error\s*=\s*)|(?:\bI18n\.t|\b_add_session_update)\(\s*)"(?<key>[^"]+)"(?:\s+if\b.*?\belse\s+"(?<alternative>[^"]+)")?')
	var undefined: Array[String] = []
	for path in ["res://core", "res://app", "res://ui"]:
		_scan_keys(path, pattern, zh, en, undefined)
	check(undefined.is_empty(), "literal UI and error codes have two translations: %s" % str(undefined))
	check(zh.has("wallet.insufficient") and en.has("wallet.insufficient"), "operating wallet rejection translates")
	var fund_keys: Array[String] = []
	for role: Dictionary in SmaFund.ROLES:
		fund_keys.append(role["personKey"])
	for client: Dictionary in SmaFund.CLIENT_POOL:
		fund_keys.append(client["nameKey"])
	for key: String in SmaFund.EVENT_CLIENT_NAME_KEYS.values():
		fund_keys.append(key)
	for pair: Dictionary in SmaHedgeOps.CURATED_PAIRS:
		fund_keys.append(pair["key"])
	for key in fund_keys:
		check(zh.has(key) and en.has(key), "fund names and hedge labels translate: %s" % key)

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
