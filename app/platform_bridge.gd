## Optional desktop Steam integration. The stock Godot export needs no SDK.
class_name SmaPlatformBridge
extends Node

const STATS_RETRY_SECONDS := 5.0

var _steam: Object
var _api_names := achievement_api_names()
var _pending: Dictionary = {}
var _stored: Dictionary = {}
var _retry := 0.0


static func achievement_api_names() -> Dictionary:
	var names := {}
	for achievement: Dictionary in SmaAcademy.ACHIEVEMENTS:
		if bool(achievement.get("localOnly", false)):
			continue
		var id := String(achievement["id"])
		names[id] = "ACH_" + id.to_upper()
	return names


func _ready() -> void:
	set_process(false)
	if OS.has_feature("web") or DisplayServer.get_name() == "headless" or not Engine.has_singleton("Steam"):
		return
	var steam := Engine.get_singleton("Steam")
	var result: Variant = steam.call("steamInitEx") if steam.has_method("steamInitEx") else {}
	if not result is Dictionary or int(result.get("status", -1)) != 0:
		push_warning("Steam initialization unavailable: %s" % str(result))
		return
	_steam = steam
	if _steam.has_method("requestCurrentStats"):
		_steam.call("requestCurrentStats")
	set_process(true)


func _process(delta: float) -> void:
	_steam.call("run_callbacks")
	if _pending.is_empty():
		return
	_retry -= delta
	if _retry <= 0.0:
		_store_pending()


static func map_steam_language(raw: String) -> String:
	var language := raw.strip_edges().to_lower()
	if language.is_empty():
		return ""
	return "zh_CN" if language in ["schinese", "tchinese"] else "en"


func preferred_locale() -> String:
	if _steam == null:
		return ""
	return map_steam_language(String(_steam.call("getCurrentGameLanguage")))


func unlock_achievement(id: String) -> void:
	sync_achievements([id])


func sync_achievements(ids: Array) -> void:
	if _steam == null:
		return
	for raw_id in ids:
		var id := String(raw_id)
		if _api_names.has(id) and not _stored.has(id):
			_pending[id] = _api_names[id]
	if not _pending.is_empty() and _retry <= 0.0:
		_store_pending()


func _store_pending() -> void:
	_retry = STATS_RETRY_SECONDS
	var to_store: Array[String] = []
	for id: String in _pending:
		var name_on_steam: String = _pending[id]
		var state: Variant = _steam.call("getAchievement", name_on_steam)
		if state is Dictionary and state.get("ret", false) and state.get("achieved", false):
			# Still store if a previous storeStats call failed after setAchievement.
			to_store.append(id)
		elif _steam.call("setAchievement", name_on_steam):
			to_store.append(id)
	if not to_store.is_empty() and _steam.call("storeStats"):
		for id in to_store:
			_stored[id] = true
			_pending.erase(id)
	if _pending.is_empty():
		_retry = 0.0
