## Procedural audio service. Synthesizes both calm modern ambient pads and
## authentic 16-bit PC-98 FM / pulse / triangle chiptune BGM loops + arcade SFX
## at runtime without external binary audio assets.
extends Node

const SAMPLE_RATE := 22050
const SFX_VOICES := 8
const MUSIC_FADE_SECONDS := 0.22
const LOOP_FADE_SECONDS := 0.02
const TALK_BLIP_MIN_MS := 65
const TALK_PITCH := [1.0, 1.018, 0.986, 1.026, 0.978, 1.009, 0.994]
const TALK_VOICES := {
	"protagonist": {"freq": 490.0, "wave": "keys", "duration": 0.031, "volume": 0.065},
	"lin_lan": {"freq": 520.0, "wave": "tri", "duration": 0.029, "volume": 0.064},
	"gu_yan": {"freq": 610.0, "wave": "pulse", "duration": 0.025, "volume": 0.055},
	"su_he": {"freq": 660.0, "wave": "keys", "duration": 0.026, "volume": 0.057},
	"zhou_heng": {"freq": 340.0, "wave": "tri", "duration": 0.031, "volume": 0.068},
	"wang": {"freq": 390.0, "wave": "fm", "duration": 0.030, "volume": 0.060},
	"chen_xi": {"freq": 560.0, "wave": "keys", "duration": 0.027, "volume": 0.059},
	"lao_chen": {"freq": 300.0, "wave": "tri", "duration": 0.032, "volume": 0.070},
	"default": {"freq": 460.0, "wave": "tri", "duration": 0.028, "volume": 0.062},
}
const SFX_KEYS := [
	"crisis_klaxon", "card_flip", "stamp_slam", "streak_up",
	"stamp_s","stamp_a","stamp_warn","rival_crash","cg_reveal",
	"cg_alarm","cg_stamp","cg_train","cg_elevator","cg_thunder","cg_bell_ring",
	"peak_profit", "stop_shield",
	"talk_protagonist", "talk_lin_lan", "talk_gu_yan", "talk_su_he", "talk_zhou_heng",
	"talk_wang", "talk_chen_xi", "talk_lao_chen", "talk_default",
	"click", "pixel_click", "pixel_coin", "pixel_coffee", "fill", "reject",
	"market_open_bell", "day_close", "achievement", "promotion", "margin_call", "story", "alert",
	"quiz_pass", "quiz_fail", "crisis_alarm",
	"headline_crisis", "headline_bull", "headline_wave", "headline_milestone",
	"prestige_buy", "mandate_sign", "mandate_payout",
	"fund_event_open", "fund_event_win",
	"award_fanfare", "ending_seal",
	"skill_cast", "bond_chime",
	"mindset_calm", "hedge_exec", "visitor_knock", "cat_purr",
	"ipo_bell", "duel_gong", "auction_chime",
]

# MIDI voicings are local to each arrangement. Phrases use four bars and
# the bass and lead grids are expressed in eighth notes.
# Each phrase revoices the local score, keeping the character of its lead.
# A / B / A' / C / D / B' / C' / E. Steps are eighth notes.
const SECTION_PLAN := [
	{"section":"verse", "phrase":0, "arp":[1,2], "gain":0.90},
	{"section":"verse", "phrase":1, "arp":[1,2,3,2], "gain":1.00},
	{"section":"verse", "phrase":0, "arp":[3,2,1,2], "gain":0.95},
	{"section":"chorus", "phrase":2, "arp":[0,1,2,3,2,1,3,2], "gain":1.16},
	{"section":"bridge", "phrase":1, "arp":[], "gain":0.78},
	{"section":"verse", "phrase":1, "arp":[2,1,2,3], "gain":1.02},
	{"section":"chorus", "phrase":2, "arp":[3,2,1,2,0,1,2,3], "gain":1.25},
	{"section":"turnaround", "phrase":2, "arp":[3,2,1,0], "gain":0.96},
]
const MUSIC_BARS := 32
const SCORES := {
	"pixel_apex": {
		"barSeconds":2.35, "harmony":"fm", "lead":"pulse", "pad":0.020, "bassLevel":0.044,
		"chords":[[50,57,62,69],[47,54,62,66],[45,52,61,64],[43,50,59,66],
			[42,49,57,64],[43,50,59,62],[45,52,61,67],[50,57,66,73]],
		"phrases":[[0,1,2,3],[4,5,6,7],[0,3,6,7]],
		"bass":[[0,0,1.8],[2.5,1,1.0],[4,0,1.6],[6.5,1,0.9]],
		"motifs":[[[0,2,1.1,12],[1.5,3,1.2,12],[3.5,2,0.9,12],[5,3,1.8,12]],
			[[0.5,1,1.0,12],[2,2,1.4,12],[4,3,1.8,12],[6.5,2,1.0,12]],
			[[0,3,2.0,12],[2.5,2,1.2,12],[4.5,1,1.0,12],[6,3,1.8,12]]],
		"kick":[[0,0.036],[4,0.028]], "hat":[[1.5,0.009],[3.5,0.011],[5.5,0.009],[7.5,0.011]],
	},
	"pixel_title": {
		"barSeconds":2.8, "harmony":"fm", "lead":"keys", "pad":0.017, "bassLevel":0.035,
		"chords":[[48,55,64,71],[47,55,62,69],[45,52,60,67],[41,48,57,64],
			[50,57,60,65],[43,50,59,65],[52,55,62,67],[48,55,62,64]],
		"phrases":[[0,1,2,3],[4,5,6,2],[3,4,5,7]],
		"bass":[[0,0,3.25],[4,1,1.5],[6,0,1.7]],
		"motifs":[[[0,2,1.5,0],[2,3,2.75,0],[5.5,1,1.75,12]],
			[[1,1,1.8,12],[3,2,1.5,0],[5,3,2.75,0]],[[0,3,2.5,0],[3,1,1,12],[4,2,3.75,0]]],
		"kick":[[0,0.014]], "hat":[[3,0.006],[6.5,0.005]],
	},
	"pixel_duel": {
		"barSeconds":1.95, "harmony":"tri", "lead":"pulse", "pad":0.016, "bassLevel":0.049,
		"chords":[[45,52,60,67],[41,48,57,64],[43,50,59,62],[40,47,56,62],
			[50,57,60,65],[52,59,62,68],[48,55,64,67],[45,52,60,69]],
		"phrases":[[0,1,2,3],[4,2,6,5],[1,2,5,7]],
		"bass":[[0,0,0.8],[1.5,1,0.7],[3,0,0.9],[4,0,0.7],[5.5,1,0.85],[7,0,0.7]],
		"motifs":[[[0.5,2,0.55,12],[1.5,1,0.7,12],[3,3,1.25,0],[5.5,2,0.7,12],[7,1,0.55,12]],
			[[0,3,1.25,0],[1.75,1,0.8,12],[3.5,2,1.4,12],[6,3,1.5,0]],
			[[0.5,1,0.8,12],[2,2,0.7,12],[3.5,3,0.9,12],[5,2,2.5,12]]],
		"kick":[[0,0.05],[2,0.032],[4,0.05],[6.5,0.038]], "hat":[[1,0.012],[3,0.014],[5,0.012],[7,0.014]],
	},
	"pixel_quant": {
		"barSeconds":2.4,"harmony":"keys","lead":"fm","pad":0.013,"bassLevel":0.028,
		"chords":[[42,49,57,64],[45,52,59,61],[40,47,54,62],[38,45,54,61],
			[47,54,62,69],[49,56,59,64],[43,50,59,66],[37,44,53,59]],
		"phrases":[[0,1,2,3],[4,5,3,6],[0,4,6,7]],
		"bass":[[0,0,1.5],[3.5,1,0.5],[4,0,1.5],[6,1,0.6]],
		"motifs":[[[0,1,0.6,12],[1,2,0.6,12],[2,3,0.8,12],[3,2,0.5,12],[5,1,0.6,12],[6,2,0.7,12]],
			[[0.5,2,0.6,12],[2,3,0.9,12],[3,1,0.6,12],[4,2,0.6,12],[6,3,1.2,12]],
			[[0,3,1.2,12],[2,2,0.8,12],[3,1,0.5,12],[4.5,2,0.8,12],[6,1,1.1,12]]],
		"kick":[[0,0.022],[4,0.017]],"hat":[[1,0.006],[3.5,0.008],[5,0.006],[7,0.008]],
	},
	"pixel_prologue": {
		"barSeconds": 2.78, "harmony":"keys", "lead":"fm", "pad":0.017, "bassLevel":0.032,
		"chords":[[45,52,60,64],[41,48,57,64],[48,55,59,64],[43,50,59,62],
			[38,45,53,60],[40,47,56,62],[43,50,57,65],[48,55,60,64]],
		"phrases":[[0,1,2,3],[4,2,1,5],[1,6,5,7]],
		"bass":[[0,0,2.6],[3,1,0.75],[4.5,0,2.0]],
		"motifs":[[[0,1,1.5,12],[2,2,1.7,12],[4.5,3,1.1,12],[6,2,1.25,12]],
			[[0.5,2,1.8,12],[3,1,1.3,12],[5,2,0.85,12],[6,3,1.7,12]],
			[[0,3,2.5,12],[3,2,1.6,12],[5,1,2.75,12]]],
		"kick":[[0,0.014],[4.5,0.012]],"hat":[[2,0.007],[6,0.009]],
	},
	"pixel_finale": {
		"barSeconds":2.6, "harmony":"tri", "lead":"fm", "pad":0.021, "bassLevel":0.043,
		"chords":[[50,57,61,66],[45,52,61,64],[47,54,62,66],[43,50,59,62],
			[42,49,57,64],[40,47,55,62],[45,52,59,67],[50,57,62,66]],
		"phrases":[[0,1,2,3],[4,2,5,6],[3,5,1,7]],
		"bass":[[0,0,1.9],[2,1,1.2],[4,0,1.4],[6.5,1,1.0]],
		"motifs":[[[0,1,1.0,12],[1,2,0.8,12],[2,3,2.6,12],[5,2,1.0,12],[6,1,1.7,12]],
			[[0,2,1.5,12],[2,3,1.7,12],[4,1,1.3,24],[6,3,1.5,12]],
			[[0,3,2.2,12],[2.5,2,1.4,12],[4,1,1.0,12],[5,2,2.9,12]]],
		"kick":[[0,0.033],[4,0.023]],"hat":[[1.5,0.008],[3,0.009],[6,0.012]],
	},
	"pixel_session": {
		"barSeconds": 2.2, "harmony": "fm", "lead": "pulse", "pad": 0.020, "bassLevel": 0.047,
		"chords": [[53, 57, 64, 67], [55, 59, 65, 69], [52, 55, 62, 67], [57, 60, 67, 71],
			[50, 53, 60, 64], [55, 59, 65, 68], [48, 52, 59, 62], [60, 64, 70, 74]],
		"phrases": [[0, 1, 2, 3], [4, 5, 6, 7], [4, 2, 0, 1]],
		"bass": [[0, 0, 1.65], [2.5, 1, 0.9], [4, 0, 1.3], [6.5, 2, 0.95]],
		"motifs": [[[0.5, 2, 0.9, 12], [2.5, 3, 0.7, 12], [4, 1, 1.5, 12], [6.5, 2, 1.0, 12]],
			[[1, 3, 1.8, 12], [3.5, 1, 0.75, 12], [5, 2, 1.2, 12], [7, 3, 0.7, 0]],
			[[0, 3, 1.75, 12], [3, 2, 0.9, 12], [5.5, 1, 1.8, 12]]],
		"kick": [[0, 0.045], [4.5, 0.030]], "hat": [[1.25, 0.011], [3.25, 0.014], [5.25, 0.010], [7.25, 0.013]],
	},
	"pixel_calm": {
		"barSeconds": 2.72, "harmony": "keys", "lead": "tri", "pad": 0.026, "bassLevel": 0.034,
		"chords": [[50, 57, 66, 73], [47, 54, 62, 69], [43, 50, 59, 66], [45, 52, 59, 62],
			[42, 49, 57, 64], [52, 55, 62, 66], [45, 52, 61, 67], [50, 54, 64, 69]],
		"phrases": [[0, 1, 2, 3], [4, 2, 5, 6], [1, 5, 6, 7]],
		"bass": [[0, 0, 3.5], [4, 0, 2.5]],
		"motifs": [[[1, 3, 2.7, 0], [4.75, 2, 2.6, 0]],
			[[0.5, 2, 2.3, 0], [3.5, 3, 1.4, 0], [5.75, 1, 1.8, 12]],
			[[2, 2, 1.75, 0], [4, 1, 1.4, 0], [6, 3, 1.7, 0]]],
		"kick": [[0, 0.019]], "hat": [[3, 0.006], [7, 0.005]],
	},
	"pixel_crisis": {
		"barSeconds": 2.0, "harmony": "tri", "lead": "fm", "pad": 0.017, "bassLevel": 0.054,
		"chords": [[45, 52, 60, 71], [41, 48, 57, 64], [38, 45, 53, 60], [40, 47, 56, 65],
			[46, 53, 61, 68], [47, 53, 57, 62], [43, 50, 58, 65], [45, 52, 60, 64]],
		"phrases": [[0, 1, 2, 3], [4, 0, 5, 3], [6, 2, 3, 7]],
		"bass": [[0, 0, 0.8], [1.5, 0, 0.8], [3, 1, 0.85], [4.75, 0, 0.75], [6, 0, 1.0], [7.25, 1, 0.6]],
		"motifs": [[[0.75, 2, 0.55, 12], [2.5, 2, 0.55, 12], [3.75, 3, 1.2, 0], [6, 2, 0.9, 12]],
			[[0, 3, 0.8, 12], [1.75, 2, 0.6, 12], [3.25, 1, 1.05, 12], [6.5, 3, 0.9, 0]],
			[[1.5, 2, 0.65, 12], [3.0, 3, 1.4, 12], [5.5, 1, 1.85, 12]]],
		"kick": [[0, 0.050], [3, 0.027], [5.5, 0.041]], "hat": [[1, 0.014], [3.75, 0.013], [6, 0.015], [7.5, 0.010]],
	},
	"ambient": {
		"barSeconds": 2.81, "harmony": "sine", "lead": "sine", "pad": 0.018, "bassLevel": 0.025,
		"chords": [[48, 55, 59, 62], [45, 52, 55, 60], [41, 48, 55, 57], [43, 50, 55, 62]],
		"phrases": [[0, 1, 2, 3], [1, 0, 2, 3], [2, 1, 3, 0]],
		"bass": [[0, 0, 5.0]],
		"motifs": [[[2, 3, 2.4, 12]], [[1, 2, 2.2, 12], [5, 3, 1.4, 12]], [[3, 1, 3.0, 12]]],
		"kick": [], "hat": [],
	},
}

var _streams: Dictionary = {}
var _bgm_cache: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _voice_index := 0
var _talk_player: AudioStreamPlayer
var _talk_step := 0
var _last_talk_ms := -TALK_BLIP_MIN_MS
var _music: AudioStreamPlayer
var _music_tail: AudioStreamPlayer
var _music_fade: Tween
var _music_mood := ""
var _composing := ""
var _current_mood := ""
var _built := false
var _master := 0.8
var _music_volume := 0.22
var _sfx_volume := 0.75
var _muted := false
var _close_cue_until := 0


const AMBIENT_MOODS := ["floor_hum", "storm_rain", "harbor_dawn"]
const AMBIENT_FADE_SECONDS := 0.8
var _ambient: AudioStreamPlayer
var _ambient_tail: AudioStreamPlayer
var _ambient_fade: Tween
var _ambient_cache := {}
var _ambient_volume := 0.35
var _ambient_target := ""
var _ambient_mood := ""
var _ambient_building := ""


static func resolve_ambient(is_pixel: bool, started: bool, paused: bool, crisis: bool,
		screen: String, story_id: String = "", muted := false, volume := 1.0) -> String:
	if not is_pixel or muted or volume <= 0.0: return ""
	if crisis or screen == "black_friday" or story_id in ["rival_margin_call", "black_friday",
			"crisis_eve", "ch3_storm_gathering", "black_friday_storm"]:
		return "storm_rain"
	if not started or screen == "apex" or story_id in ["s2_apex_summit", "epilogue"]:
		return "harbor_dawn"
	if paused or not story_id.is_empty() or screen in ["academy", "story", "glossary", "settings", "replay"]:
		return ""
	return "floor_hum"


# Synthesize a little past the loop boundary, then overlap the extra audio
# with the head. Keep the RNG and filter history local to each render.
class AmbientLoop:
	const LENGTH := SAMPLE_RATE * 7
	const BLEND := 4410
	var samples := PackedFloat32Array()
	var rng: SmaRng
	var mood: String
	var cursor := 0
	var low := 0.0
	var mid := 0.0

	func _init(id: String) -> void:
		mood = id
		rng = SmaRng.new("farview-room|" + mood)
		samples.resize(LENGTH + BLEND)

	func render_block() -> bool:
		var end := mini(samples.size(), cursor + 8192)
		for i in range(cursor, end):
			var t := float(i) / SAMPLE_RATE
			var noise := rng.range_float(-1.0, 1.0)
			low += 0.013 * (noise - low)
			mid += 0.24 * (noise - mid)
			match mood:
				"floor_hum":
					samples[i] = 0.095 * low + 0.003 * sin(TAU * 60.0 * t)
				"storm_rain":
					var rumble := maxf(0.0, t - 2.1)
					var thunder := minf(1.0, rumble * 3.0) * exp(-1.3 * rumble)
					samples[i] = (0.058 * mid + 0.007 * noise) * (0.8 + 0.16 * sin(t * 3.3)) \
						+ thunder * (0.5 * low + 0.052 * sin(TAU * (68.0 - 2.5 * rumble) * rumble))
				"harbor_dawn":
					samples[i] = (0.16 * low + 0.012 * mid) * (0.65 + 0.3 * sin(TAU * t / 7.0))
		cursor = end
		return end == samples.size()

	func finish(service: Node) -> AudioStreamWAV:
		if mood == "floor_hum":
			for when in [0.71, 0.83, 1.08, 2.9, 4.56, 4.64, 5.03, 6.46]:
				service._mix_note(samples, rng.range_float(360, 770), when, 0.031, 0.022, "keys", 0.001, 0.028)
				service._mix_drum(samples, when, 0.028, false, rng)
			service._mix_note(samples, 1320, 3.56, 0.059, 0.014, "tri", 0.002, 0.052)
		elif mood == "harbor_dawn":
			service._mix_note(samples, 392, 4.1, 1.52, 0.008, "bell", 0.035, 1.46)
			service._mix_note(samples, 790, 4.12, 0.95, 0.004, "sine", 0.04, 0.9)
		for i in BLEND:
			var blend := smoothstep(0.0, float(BLEND - 1), float(i))
			samples[i] = lerpf(samples[LENGTH + i], samples[i], blend)
		samples.resize(LENGTH)
		return service._pack_buffer(samples, true)


func set_ambient_mood(mood: String) -> void:
	_ambient_target = mood if mood in AMBIENT_MOODS else ""
	_request_ambient()


func _request_ambient() -> void:
	if not _built: return
	if _muted or _master <= 0.0 or _ambient_volume <= 0.0:
		if _ambient_mood.is_empty() and not _ambient.playing and not _ambient_tail.playing: return
		if _ambient_fade: _ambient_fade.kill()
		_ambient.stop()
		_ambient_tail.stop()
		_ambient_mood = ""
		return
	if _ambient_target == _ambient_mood: return
	if not _ambient_target.is_empty() and not _ambient_cache.has(_ambient_target):
		if _ambient_building.is_empty(): _compose_ambient(_ambient_target)
		return
	if _ambient_fade: _ambient_fade.kill()
	_ambient_mood = _ambient_target
	_ambient_fade = create_tween().set_parallel(true)
	if _ambient_mood.is_empty():
		for player: AudioStreamPlayer in [_ambient, _ambient_tail]:
			_ambient_fade.tween_property(player, "volume_linear", 0.0, AMBIENT_FADE_SECONDS)
		_ambient_fade.chain().tween_callback(_ambient.stop)
	else:
		if _ambient_tail.volume_linear < _ambient.volume_linear or not _ambient_tail.playing:
			var outgoing := _ambient
			_ambient = _ambient_tail
			_ambient_tail = outgoing
		_ambient.stop()
		_ambient.stream = _ambient_cache[_ambient_mood]
		_ambient.volume_linear = 0.0
		_ambient.play()
		_ambient_fade.tween_property(_ambient, "volume_linear", 1.0, AMBIENT_FADE_SECONDS)
		_ambient_fade.tween_property(_ambient_tail, "volume_linear", 0.0, AMBIENT_FADE_SECONDS)
	_ambient_fade.chain().tween_callback(_ambient_tail.stop)


func _compose_ambient(mood: String) -> void:
	_ambient_building = mood
	var loop := AmbientLoop.new(mood)
	while not loop.render_block():
		await get_tree().process_frame
		if not _built or _muted or _master <= 0.0 or _ambient_volume <= 0.0 or mood != _ambient_target:
			_ambient_building = ""
			_request_ambient()
			return
	_ambient_cache[mood] = loop.finish(self)
	_ambient_building = ""
	_request_ambient()


static func resolve_mood(is_pixel: bool, started: bool, paused: bool,
		crisis: bool, screen: String, duel_active := false, apex_active := false) -> String:
	if not is_pixel:
		return "ambient"
	if crisis:
		return "pixel_crisis"
	if not started: return "pixel_title"
	if screen == "challenges" and duel_active: return "pixel_duel"
	if screen == "fund" and apex_active: return "pixel_apex"
	if screen=="quant": return "pixel_quant"
	if paused or screen in ["academy", "story", "glossary", "settings", "replay"]:
		return "pixel_calm"
	return "pixel_session"


static func headline_sound(tone: String) -> String:
	match tone:
		"crisis":
			return "headline_crisis"
		"bull":
			return "headline_bull"
		"wave":
			return "headline_wave"
		_:
			return "headline_milestone"


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_ensure_buses()
	_build()
	_apply_volumes()


func _exit_tree() -> void:
	_built = false
	if _ambient_fade: _ambient_fade.kill()
	_ambient_cache.clear()
	if _music_fade != null:
		_music_fade.kill()
	for player in [_music, _music_tail, _talk_player, _ambient, _ambient_tail]:
		if player != null:
			player.stop()
			player.stream = null
	for player in _voices:
		player.stop()
		player.stream = null
	_streams.clear()
	_bgm_cache.clear()
	_voices.clear()


func _ensure_buses() -> void:
	for bus_name in ["Music", "SFX", "Ambient"]:
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		var index := AudioServer.bus_count
		AudioServer.add_bus(index)
		AudioServer.set_bus_name(index, bus_name)
		AudioServer.set_bus_send(index, "Master")


func _build() -> void:
	_build_streams()
	# Keep dialogue pitch and skip/stop independent of trade and notification cues.
	_talk_player = AudioStreamPlayer.new()
	_talk_player.bus = "SFX"
	add_child(_talk_player)
	for index in SFX_VOICES:
		var player := AudioStreamPlayer.new()
		player.bus = "SFX"
		add_child(player)
		_voices.append(player)
	_music = AudioStreamPlayer.new()
	_music_tail = AudioStreamPlayer.new()
	for player: AudioStreamPlayer in [_music, _music_tail]:
		player.bus = "Music"
		add_child(player)
	_ambient = AudioStreamPlayer.new()
	_ambient_tail = AudioStreamPlayer.new()
	for player: AudioStreamPlayer in [_ambient, _ambient_tail]:
		player.bus = "Ambient"
		add_child(player)
	_built = true


func _thunder() -> AudioStreamWAV:
	var rng := SmaRng.new("storm-phone")
	var buffer := PackedFloat32Array()
	buffer.resize(int(1.65*SAMPLE_RATE))
	var low := 0.0
	for i in buffer.size():
		var t := float(i)/SAMPLE_RATE
		low = lerpf(low,rng.range_float(-1,1),0.065)
		var gain := minf(1.0,t*45.0)*exp(-2.6*t)*(1.0+0.25*sin(22*t))
		buffer[i] = (low*0.91+sin(310*t-48*t*t)*0.08)*gain
	return _pack_buffer(buffer,false)


func _build_streams() -> void:
	var stamps := {"stamp_s":[659,988,1319,1661],"stamp_a":[523,784],"stamp_warn":[147,98],"cg_reveal":[330,494,659,784,988,1319]}
	for id in stamps:
		var notes := []
		if id!="cg_reveal":
			notes.append({"freq":82,"start":0.0,"duration":0.13,"wave":"fm","volume":0.18})
			notes.append({"freq":175,"start":0.0,"duration":0.045,"wave":"pulse","volume":0.07})
		for i in stamps[id].size():
			notes.append({"freq":stamps[id][i],"start":0.025+i*0.066,"duration":0.34 if id=="cg_reveal" else 0.18,
				"wave":"keys" if id=="cg_reveal" else "tri","volume":0.061})
		_streams[id] = _chip_sequence(notes)
	var slide := PackedFloat32Array()
	slide.resize(int(SAMPLE_RATE*0.65))
	for i in slide.size():
		var t := float(i)/slide.size()
		slide[i] = _osc(0.65*(760*t-358*t*t),"fm")*0.15*minf(1,t*120)*(1-t*t)
	_streams["rival_crash"] = _pack_buffer(slide,false)
	_streams["cg_thunder"] = _thunder()
	_streams["cg_alarm"] = _chip_sequence([
		{"freq":830,"start":0,"duration":0.08,"wave":"tri","volume":0.1},
		{"freq":830,"start":0.13,"duration":0.085,"wave":"tri","volume":0.08}])
	_streams["cg_stamp"] = _chip_sequence([
		{"freq":126,"start":0,"duration":0.13,"wave":"fm","volume":0.19},
		{"freq":67,"start":0.02,"duration":0.18,"wave":"tri","volume":0.14},
		{"freq":640,"start":0,"duration":0.043,"wave":"pulse","volume":0.09}])
	_streams["streak_up"] = _chip_sequence([
		{"freq":659.25,"start":0.0,"duration":0.12,"volume":0.13,"wave":"bell"},
		{"freq":830.61,"start":0.075,"duration":0.14,"volume":0.13,"wave":"bell"},
		{"freq":1318.51,"start":0.15,"duration":0.25,"volume":0.11,"wave":"bell"}])
	_streams["stamp_slam"] = _streams["cg_stamp"]
	_streams["crisis_klaxon"] = _chip_sequence([
		{"freq":523,"start":0,"duration":0.16,"wave":"pulse","volume":0.10},
		{"freq":392,"start":0.18,"duration":0.22,"wave":"fm","volume":0.14}])
	_streams["duel_gong"] = _chip_sequence([
		{"freq":440,"start":0,"duration":0.65,"wave":"bell","volume":0.17},
		{"freq":1192,"start":0,"duration":0.27,"wave":"fm","volume":0.07}])
	_streams["card_flip"] = _chip_sequence([
		{"freq":196,"start":0,"duration":0.044,"wave":"tri","volume":0.10},
		{"freq":1250,"start":0.027,"duration":0.045,"wave":"fm","volume":0.035},
		{"freq":360,"start":0.056,"duration":0.053,"wave":"keys","volume":0.09}])
	_streams["cg_train"] = _chip_sequence([
		{"freq":93,"start":0,"duration":0.12,"wave":"fm","volume":0.11},
		{"freq":74,"start":0.14,"duration":0.15,"wave":"fm","volume":0.09},
		{"freq":93,"start":0.55,"duration":0.12,"wave":"fm","volume":0.09},
		{"freq":74,"start":0.69,"duration":0.16,"wave":"fm","volume":0.07}])
	_streams["cg_elevator"] = _chip_sequence([
		{"freq":987.77,"start":0,"duration":0.35,"wave":"keys","volume":0.095},
		{"freq":659.25,"start":0.19,"duration":0.44,"wave":"keys","volume":0.09}])
	_streams["cg_bell_ring"] = _chip_sequence([
		{"freq":523.25,"start":0,"duration":0.65,"wave":"fm","volume":0.10},
		{"freq":1318.51,"start":0,"duration":0.24,"wave":"keys","volume":0.06},
		{"freq":1046.5,"start":0.18,"duration":0.65,"wave":"tri","volume":0.058}])
	_streams["click"] = _tone(760.0, 0.045, 0.10, 0.002, 0.035)
	_streams["pixel_click"] = _chip_sequence([
		{"freq": 1046.50, "start": 0.0, "duration": 0.018, "volume": 0.11, "wave": "pulse"},
		{"freq": 659.25, "start": 0.016, "duration": 0.024, "volume": 0.09, "wave": "pulse"},
	])
	_streams["pixel_coin"] = _chip_sequence([
		{"freq": 987.77, "start": 0.0, "duration": 0.055, "volume": 0.15, "wave": "pulse"},
		{"freq": 1318.51, "start": 0.05, "duration": 0.16, "volume": 0.16, "wave": "pulse"},
	])
	_streams["pixel_coffee"] = _chip_sequence([
		{"freq": 523.25, "start": 0.0, "duration": 0.05, "volume": 0.11, "wave": "tri"},
		{"freq": 659.25, "start": 0.045, "duration": 0.05, "volume": 0.11, "wave": "tri"},
		{"freq": 783.99, "start": 0.09, "duration": 0.09, "volume": 0.12, "wave": "fm"},
	])
	_streams["fill"] = _sequence([
		{"freq": 620.0, "start": 0.0, "duration": 0.07, "volume": 0.16},
		{"freq": 880.0, "start": 0.06, "duration": 0.11, "volume": 0.16},
	])
	_streams["peak_profit"] = _chip_sequence([
		{"freq": 783.99, "start": 0.0, "duration": 0.09, "volume": 0.12, "wave": "tri"},
		{"freq": 987.77, "start": 0.08, "duration": 0.10, "volume": 0.12, "wave": "tri"},
		{"freq": 1567.98, "start": 0.17, "duration": 0.22, "volume": 0.13, "wave": "fm"},
	])
	_streams["stop_shield"] = _chip_sequence([
		{"freq": 329.63, "start": 0.0, "duration": 0.11, "volume": 0.12, "wave": "tri"},
		{"freq": 493.88, "start": 0.10, "duration": 0.18, "volume": 0.11, "wave": "fm"},
	])
	_streams["reject"] = _tone(150.0, 0.20, 0.16, 0.005, 0.18)
	for key in ["market_open_bell", "day_close"]:
		_streams[key] = _chip_sequence(_hall_reflections(market_bell_notes(key)))
	_streams["achievement"] = _chip_sequence([
		{"freq": 523.25, "start": 0.0, "duration": 0.10, "volume": 0.14, "wave": "pulse"},
		{"freq": 659.25, "start": 0.09, "duration": 0.10, "volume": 0.14, "wave": "pulse"},
		{"freq": 783.99, "start": 0.18, "duration": 0.10, "volume": 0.14, "wave": "pulse"},
		{"freq": 1046.50, "start": 0.27, "duration": 0.28, "volume": 0.15, "wave": "fm"},
	])
	_streams["promotion"] = _chip_sequence([
		{"freq": 392.00, "start": 0.0, "duration": 0.14, "volume": 0.14, "wave": "pulse"},
		{"freq": 523.25, "start": 0.13, "duration": 0.14, "volume": 0.14, "wave": "pulse"},
		{"freq": 659.25, "start": 0.26, "duration": 0.14, "volume": 0.14, "wave": "pulse"},
		{"freq": 783.99, "start": 0.39, "duration": 0.32, "volume": 0.16, "wave": "fm"},
	])
	_streams["margin_call"] = _sequence([
		{"freq": 220.0, "start": 0.0, "duration": 0.22, "volume": 0.17},
		{"freq": 174.61, "start": 0.24, "duration": 0.22, "volume": 0.17},
		{"freq": 220.0, "start": 0.48, "duration": 0.28, "volume": 0.17},
	])
	_streams["story"] = _chip_sequence([
		{"freq": 440.0, "start": 0.0, "duration": 0.10, "volume": 0.10, "wave": "fm"},
		{"freq": 554.37, "start": 0.09, "duration": 0.16, "volume": 0.10, "wave": "fm"},
	])
	_streams["alert"] = _chip_sequence([
		{"freq": 880.0, "start": 0.0, "duration": 0.08, "volume": 0.14, "wave": "pulse"},
		{"freq": 1174.66, "start": 0.09, "duration": 0.15, "volume": 0.14, "wave": "pulse"},
	])
	_streams["quiz_pass"] = _chip_sequence([
		{"freq": 587.33, "start": 0.0, "duration": 0.10, "volume": 0.13, "wave": "pulse"},
		{"freq": 739.99, "start": 0.09, "duration": 0.10, "volume": 0.13, "wave": "pulse"},
		{"freq": 880.00, "start": 0.18, "duration": 0.22, "volume": 0.14, "wave": "fm"},
	])
	_streams["quiz_fail"] = _sequence([
		{"freq": 329.63, "start": 0.0, "duration": 0.14, "volume": 0.13},
		{"freq": 261.63, "start": 0.13, "duration": 0.22, "volume": 0.13},
	])
	_streams["crisis_alarm"] = _sequence([
		{"freq": 196.00, "start": 0.0, "duration": 0.24, "volume": 0.16},
		{"freq": 185.00, "start": 0.26, "duration": 0.28, "volume": 0.16},
	])
	_streams["headline_crisis"] = _chip_sequence([
		{"freq": 440.00, "start": 0.00, "duration": 0.075, "volume": 0.15, "wave": "pulse"},
		{"freq": 466.16, "start": 0.08, "duration": 0.075, "volume": 0.15, "wave": "pulse"},
		{"freq": 440.00, "start": 0.16, "duration": 0.075, "volume": 0.14, "wave": "pulse"},
		{"freq": 329.63, "start": 0.24, "duration": 0.220, "volume": 0.15, "wave": "fm"},
	])
	_streams["headline_bull"] = _chip_sequence([
		{"freq": 523.25, "start": 0.00, "duration": 0.07, "volume": 0.13, "wave": "pulse"},
		{"freq": 659.25, "start": 0.06, "duration": 0.07, "volume": 0.13, "wave": "pulse"},
		{"freq": 783.99, "start": 0.12, "duration": 0.07, "volume": 0.14, "wave": "pulse"},
		{"freq": 987.77, "start": 0.18, "duration": 0.08, "volume": 0.14, "wave": "fm"},
		{"freq": 1174.66, "start": 0.25, "duration": 0.24, "volume": 0.15, "wave": "fm"},
	])
	_streams["headline_wave"] = _chip_sequence([
		{"freq": 587.33, "start": 0.00, "duration": 0.065, "volume": 0.11, "wave": "tri"},
		{"freq": 739.99, "start": 0.06, "duration": 0.065, "volume": 0.12, "wave": "tri"},
		{"freq": 880.00, "start": 0.12, "duration": 0.075, "volume": 0.12, "wave": "fm"},
		{"freq": 1174.66, "start": 0.19, "duration": 0.190, "volume": 0.13, "wave": "fm"},
	])
	_streams["headline_milestone"] = _chip_sequence([
		{"freq": 783.99, "start": 0.00, "duration": 0.08, "volume": 0.13, "wave": "fm"},
		{"freq": 987.77, "start": 0.07, "duration": 0.08, "volume": 0.13, "wave": "fm"},
		{"freq": 1174.66, "start": 0.14, "duration": 0.09, "volume": 0.14, "wave": "fm"},
		{"freq": 1567.98, "start": 0.22, "duration": 0.26, "volume": 0.14, "wave": "fm"},
	])
	_streams["prestige_buy"] = _chip_sequence([
		{"freq": 261.63, "start": 0.00, "duration": 0.28, "volume": 0.11, "wave": "tri"},
		{"freq": 523.25, "start": 0.00, "duration": 0.08, "volume": 0.14, "wave": "pulse"},
		{"freq": 659.25, "start": 0.07, "duration": 0.08, "volume": 0.14, "wave": "pulse"},
		{"freq": 783.99, "start": 0.14, "duration": 0.08, "volume": 0.14, "wave": "pulse"},
		{"freq": 987.77, "start": 0.21, "duration": 0.09, "volume": 0.15, "wave": "fm"},
		{"freq": 1046.50, "start": 0.29, "duration": 0.12, "volume": 0.15, "wave": "fm"},
		{"freq": 1318.51, "start": 0.36, "duration": 0.34, "volume": 0.16, "wave": "fm"},
	])
	_streams["mandate_sign"] = _chip_sequence([
		{"freq": 392.00, "start": 0.00, "duration": 0.04, "volume": 0.13, "wave": "pulse"},
		{"freq": 587.33, "start": 0.05, "duration": 0.09, "volume": 0.13, "wave": "pulse"},
		{"freq": 783.99, "start": 0.13, "duration": 0.19, "volume": 0.15, "wave": "fm"},
	])
	_streams["mandate_payout"] = _chip_sequence([
		{"freq": 659.25, "start": 0.00, "duration": 0.06, "volume": 0.14, "wave": "pulse"},
		{"freq": 830.61, "start": 0.055, "duration": 0.06, "volume": 0.14, "wave": "pulse"},
		{"freq": 987.77, "start": 0.11, "duration": 0.06, "volume": 0.14, "wave": "pulse"},
		{"freq": 1318.51, "start": 0.165, "duration": 0.10, "volume": 0.15, "wave": "fm"},
		{"freq": 1661.22, "start": 0.25, "duration": 0.26, "volume": 0.15, "wave": "fm"},
	])
	_streams["fund_event_open"] = _chip_sequence([
		{"freq": 698.46, "start": 0.00, "duration": 0.09, "volume": 0.12, "wave": "fm"},
		{"freq": 880.00, "start": 0.09, "duration": 0.18, "volume": 0.13, "wave": "fm"},
	])
	_streams["fund_event_win"] = _chip_sequence([
		{"freq": 523.25, "start": 0.00, "duration": 0.075, "volume": 0.13, "wave": "fm"},
		{"freq": 783.99, "start": 0.07, "duration": 0.075, "volume": 0.14, "wave": "fm"},
		{"freq": 1046.50, "start": 0.14, "duration": 0.085, "volume": 0.14, "wave": "fm"},
		{"freq": 1318.51, "start": 0.22, "duration": 0.24, "volume": 0.15, "wave": "fm"},
	])
	_streams["award_fanfare"] = _chip_sequence([
		{"freq": 392.00, "start": 0.00, "duration": 0.085, "volume": 0.14, "wave": "pulse"},
		{"freq": 523.25, "start": 0.08, "duration": 0.085, "volume": 0.14, "wave": "pulse"},
		{"freq": 659.25, "start": 0.16, "duration": 0.085, "volume": 0.14, "wave": "pulse"},
		{"freq": 783.99, "start": 0.24, "duration": 0.120, "volume": 0.15, "wave": "fm"},
		{"freq": 659.25, "start": 0.36, "duration": 0.080, "volume": 0.13, "wave": "pulse"},
		{"freq": 1046.50, "start": 0.44, "duration": 0.380, "volume": 0.16, "wave": "fm"},
	])
	_streams["ending_seal"] = _chip_sequence([
		{"freq": 261.63, "start": 0.00, "duration": 0.42, "volume": 0.11, "wave": "tri"},
		{"freq": 392.00, "start": 0.06, "duration": 0.36, "volume": 0.12, "wave": "fm"},
		{"freq": 523.25, "start": 0.14, "duration": 0.34, "volume": 0.13, "wave": "fm"},
		{"freq": 659.25, "start": 0.24, "duration": 0.34, "volume": 0.14, "wave": "fm"},
		{"freq": 1046.50, "start": 0.34, "duration": 0.46, "volume": 0.15, "wave": "fm"},
	])
	_streams["skill_cast"] = _chip_sequence([
		{"freq": 783.99, "start": 0.00, "duration": 0.055, "volume": 0.13, "wave": "fm"},
		{"freq": 1174.66, "start": 0.05, "duration": 0.065, "volume": 0.13, "wave": "pulse"},
		{"freq": 1567.98, "start": 0.11, "duration": 0.160, "volume": 0.14, "wave": "fm"},
	])
	_streams["bond_chime"] = _chip_sequence([
		{"freq": 523.25, "start": 0.00, "duration": 0.09, "volume": 0.12, "wave": "tri"},
		{"freq": 659.25, "start": 0.07, "duration": 0.09, "volume": 0.12, "wave": "tri"},
		{"freq": 783.99, "start": 0.14, "duration": 0.11, "volume": 0.13, "wave": "fm"},
		{"freq": 987.77, "start": 0.22, "duration": 0.22, "volume": 0.13, "wave": "fm"},
	])
	_streams["mindset_calm"] = _chip_sequence([
		{"freq": 440.00, "start": 0.00, "duration": 0.14, "volume": 0.11, "wave": "tri"},
		{"freq": 392.00, "start": 0.12, "duration": 0.14, "volume": 0.11, "wave": "tri"},
		{"freq": 329.63, "start": 0.24, "duration": 0.18, "volume": 0.11, "wave": "tri"},
		{"freq": 523.25, "start": 0.34, "duration": 0.28, "volume": 0.10, "wave": "sine"},
	])
	_streams["hedge_exec"] = _chip_sequence([
		{"freq": 659.25, "start": 0.00, "duration": 0.055, "volume": 0.13, "wave": "pulse"},
		{"freq": 493.88, "start": 0.045, "duration": 0.055, "volume": 0.12, "wave": "pulse"},
		{"freq": 987.77, "start": 0.095, "duration": 0.130, "volume": 0.14, "wave": "fm"},
	])
	_streams["visitor_knock"] = _chip_sequence([
		{"freq": 293.66, "start": 0.00, "duration": 0.035, "volume": 0.12, "wave": "tri"},
		{"freq": 329.63, "start": 0.075, "duration": 0.035, "volume": 0.12, "wave": "tri"},
		{"freq": 880.00, "start": 0.16, "duration": 0.10, "volume": 0.12, "wave": "fm"},
		{"freq": 1174.66, "start": 0.24, "duration": 0.16, "volume": 0.11, "wave": "fm"},
	])
	_streams["cat_purr"] = _chip_sequence([
		{"freq": 587.33, "start": 0.00, "duration": 0.06, "volume": 0.11, "wave": "tri"},
		{"freq": 830.61, "start": 0.05, "duration": 0.08, "volume": 0.12, "wave": "tri"},
		{"freq": 698.46, "start": 0.12, "duration": 0.11, "volume": 0.11, "wave": "tri"},
		{"freq": 523.25, "start": 0.21, "duration": 0.13, "volume": 0.09, "wave": "sine"},
	])
	_streams["ipo_bell"] = _chip_sequence([
		{"freq": 1046.50, "start": 0.00, "duration": 0.14, "volume": 0.14, "wave": "fm"},
		{"freq": 1567.98, "start": 0.02, "duration": 0.16, "volume": 0.12, "wave": "fm"},
		{"freq": 1046.50, "start": 0.15, "duration": 0.24, "volume": 0.14, "wave": "fm"},
		{"freq": 2093.00, "start": 0.17, "duration": 0.30, "volume": 0.12, "wave": "sine"},
	])
	_streams["auction_chime"] = _chip_sequence([
		{"freq": 880.00, "start": 0.00, "duration": 0.05, "volume": 0.12, "wave": "pulse"},
		{"freq": 880.00, "start": 0.08, "duration": 0.05, "volume": 0.12, "wave": "pulse"},
		{"freq": 1318.51, "start": 0.16, "duration": 0.18, "volume": 0.14, "wave": "fm"},
	])
	for id in TALK_VOICES:
		var note: Dictionary = TALK_VOICES[id].duplicate()
		note["start"] = 0.0
		_streams["talk_" + id] = _chip_sequence([note])


func _osc(phase: float, wave: String) -> float:
	var p := fposmod(phase, 1.0)
	match wave:
		"bell":
			return 0.80 * sin(TAU * phase) + 0.14 * sin(TAU * phase * 2.76) + 0.06 * sin(TAU * phase * 4.09)
		"keys":
			return 0.84 * sin(TAU * p) + 0.12 * sin(TAU * 2.0 * p) + 0.04 * sin(TAU * 3.0 * p)
		"pulse":
			return 0.72 if p < 0.25 else -0.28
		"tri":
			return 4.0 * absf(p - 0.5) - 1.0
		"fm":
			return sin(TAU * p + 1.15 * sin(TAU * 2.0 * p))
		_:
			return sin(TAU * p) * 0.78 + sin(TAU * 2.0 * p) * 0.22


func _tone(freq: float, duration: float, volume: float,
		attack: float = 0.004, release: float = 0.05) -> AudioStreamWAV:
	var count := maxi(1, int(SAMPLE_RATE * duration))
	var data := PackedByteArray()
	data.resize(count * 2)
	for index in count:
		var time := float(index) / float(SAMPLE_RATE)
		var attack_gain := clampf(time / maxf(0.0001, attack), 0.0, 1.0)
		var release_gain := clampf((duration - time) / maxf(0.0001, release), 0.0, 1.0)
		var envelope := attack_gain * release_gain
		var sample := sin(TAU * freq * time) * 0.78 + sin(TAU * freq * 2.0 * time) * 0.22
		var value := int(clampf(sample * envelope * volume, -1.0, 1.0) * 32767.0)
		data[index * 2] = value & 0xFF
		data[index * 2 + 1] = (value >> 8) & 0xFF
	return _wav(data, count, false)


func _sequence(notes: Array) -> AudioStreamWAV:
	return _chip_sequence(notes)


func _chip_sequence(notes: Array) -> AudioStreamWAV:
	var total := 0.01
	for note in notes:
		total = maxf(total, float(note["start"]) + float(note["duration"]))
	var count := maxi(1, int(SAMPLE_RATE * total))
	var buffer := PackedFloat32Array()
	buffer.resize(count)
	for note in notes:
		var freq := float(note["freq"])
		var start := float(note["start"])
		var duration := float(note["duration"])
		var volume := float(note["volume"])
		var wave := String(note.get("wave", "sine"))
		var first := int(SAMPLE_RATE * start)
		var note_count := int(SAMPLE_RATE * duration)
		for offset in note_count:
			var index := first + offset
			if index < 0 or index >= count:
				continue
			var time := float(offset) / float(SAMPLE_RATE)
			var envelope := clampf(time / 0.003, 0.0, 1.0) \
				* clampf((duration - time) / 0.035, 0.0, 1.0)
			buffer[index] += _osc(freq * time, wave) * envelope * volume
	return _pack_buffer(buffer, false)


static func _soft_pcm(sample: float) -> int:
	# Leave headroom even for coincident voices and very large inputs.
	return roundi(32112.0 * tanh(sample)) if is_finite(sample) else 0


func _pack_buffer(buffer: PackedFloat32Array, looped: bool) -> AudioStreamWAV:
	var count := buffer.size()
	var data := PackedByteArray()
	data.resize(count * 2)
	for index in count:
		data.encode_s16(index * 2, _soft_pcm(buffer[index]))
	return _wav(data, count, looped)


func _mix_note(buffer: PackedFloat32Array, freq: float, start: float, duration: float,
		vol: float, wave: String, attack: float = 0.008, release: float = 0.08) -> void:
	if freq <= 0.0:
		return
	var total := buffer.size()
	var first := int(SAMPLE_RATE * start)
	var n := int(SAMPLE_RATE * duration)
	for i in n:
		var idx := first + i
		if idx < 0 or idx >= total:
			continue
		var t := float(i) / float(SAMPLE_RATE)
		var env := clampf(t / maxf(0.001, attack), 0.0, 1.0) \
			* clampf((duration - t) / maxf(0.001, release), 0.0, 1.0)
		buffer[idx] += _osc(freq * t, wave) * env * vol


static func _pitch(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


static func market_bell_notes(sound: String) -> Array:
	if sound == "market_open_bell":
		return [
			{"freq": 784.0, "start": 0.0, "duration": 0.40, "volume": 0.16, "wave": "bell"},
			{"freq": 1046.5, "start": 0.15, "duration": 0.50, "volume": 0.15, "wave": "bell"},
		]
	if sound == "day_close":
		return [
			{"freq": 659.25, "start": 0.0, "duration": 0.16, "volume": 0.12, "wave": "keys"},
			{"freq": 523.25, "start": 0.12, "duration": 0.17, "volume": 0.12, "wave": "keys"},
			{"freq": 392.0, "start": 0.24, "duration": 0.24, "volume": 0.13, "wave": "tri"},
		]
	return []


static func _hall_reflections(strikes: Array) -> Array:
	var notes := strikes.duplicate()
	for tap in [[0.083, 0.20], [0.177, 0.115], [0.308, 0.066], [0.491, 0.032]]:
		for strike: Dictionary in strikes:
			var echo := strike.duplicate()
			echo.start += tap[0]
			echo.volume *= tap[1]
			echo.wave = "sine"
			notes.append(echo)
	return notes


static func music_duration(mood: String) -> float:
	return float(SCORES.get(mood, SCORES["ambient"])["barSeconds"]) * MUSIC_BARS


## The arrangement can be inspected without allocating or synthesizing audio.
static func music_bar(mood: String, index: int) -> Dictionary:
	var score: Dictionary = SCORES.get(mood, SCORES["ambient"])
	var bar := posmod(index, MUSIC_BARS)
	var part := bar / 4
	var plan: Dictionary = SECTION_PLAN[part]
	var phrase: int = plan.phrase
	var beat := bar % 4
	var bridge: bool = plan.section == "bridge"
	var chorus: bool = plan.section == "chorus"
	var chord: Array = score.chords[score.phrases[phrase][beat]].duplicate()
	# Move up a fourth for the bridge, then pivot back before the reprise.
	if bridge and beat < 3:
		for i in chord.size(): chord[i] += 5
	var bass := []
	for step: Array in score.bass:
		if bridge and step[0] > 0: continue
		var pitch := float(chord[step[1]]) - (12.0 if step[1] == 0 or chord[step[1]] > 57 else 0.0)
		bass.append([step[0], pitch, 5.5 if bridge else step[2]])
	var melody := []
	var motif := 0 if bridge or part == 7 else phrase
	for step: Array in score.motifs[motif]:
		var pitch := float(chord[step[1]]) + float(step[3])
		if bridge or (part == 7 and beat >= 2):
			if pitch >= 69: pitch -= 12
		elif (part in [2, 5, 6] and step[0] >= 3.0 and pitch <= 74):
			pitch += 12
		melody.append([step[0], pitch, step[2]])
	var arp := []
	for i in plan.arp.size():
		var pitch := float(chord[plan.arp[i]]) + 12.0
		if chorus and pitch <= 68: pitch += 12
		arp.append([0.5 + i * 8.0 / plan.arp.size(), pitch, 0.47 if chorus else 0.72])
	var fill := []
	if bar in [15, 31]:
		for offset in [6.0, 6.75, 7.25, 7.5, 7.75]:
			fill.append([offset, (0.013 + 0.012 * (offset - 6.0)) * (0.25 if mood == "ambient" else 1.0)])
	return {"seconds":score.barSeconds, "section":plan.section, "gain":plan.gain,
		"harmony":chord, "bass":bass, "melody":melody, "arp":arp, "fill":fill,
		"kick":[] if bridge else score.kick.duplicate(true), "hat":[] if bridge else score.hat.duplicate(true)}


func _compose_music(mood: String) -> void:
	_composing = mood
	await get_tree().process_frame
	var score: Dictionary = SCORES[mood]
	var buffer := PackedFloat32Array()
	buffer.resize(roundi(music_duration(mood) * SAMPLE_RATE))
	var drum_rng := SmaRng.new("sma-drum|" + mood)
	for bar_index in MUSIC_BARS:
		if not _music_requested(mood):
			_composing = ""
			_request_music()
			return
		var bar := music_bar(mood, bar_index)
		var seconds := float(bar["seconds"])
		var start := float(bar_index) * seconds
		var eighth := seconds / 8.0
		for pitch: float in bar["harmony"]:
			_mix_note(buffer, _pitch(pitch), start, seconds * 0.9, float(score.pad) * bar.gain,
				score["harmony"], 0.06, 0.28)
			await get_tree().process_frame
		for step: Array in bar["bass"]:
			_mix_note(buffer, _pitch(step[1]), start + float(step[0]) * eighth, float(step[2]) * eighth,
				float(score["bassLevel"]), "tri", 0.018, 0.10)
		for step: Array in bar["melody"]:
			_mix_note(buffer, _pitch(step[1]), start + float(step[0]) * eighth, float(step[2]) * eighth,
				0.025 * bar.gain, score["lead"], 0.016, 0.09)
		await get_tree().process_frame
		for step: Array in bar.arp:
			_mix_note(buffer, _pitch(step[1]), start + step[0] * eighth, step[2] * eighth,
				0.012 * bar.gain, "keys" if mood != "ambient" else "sine", 0.009, 0.095)
		for step: Array in bar.fill:
			var hit: float = start + step[0] * eighth
			_mix_drum(buffer, hit, step[1], false, drum_rng)
			_mix_note(buffer, 178.0, hit, 0.058, step[1] * 0.72, "tri", 0.002, 0.055)
		for step: Array in bar["kick"]:
			_mix_drum(buffer, start + float(step[0]) * eighth, float(step[1]), true, drum_rng)
		for step: Array in bar["hat"]:
			_mix_drum(buffer, start + float(step[0]) * eighth, float(step[1]), false, drum_rng)
		await get_tree().process_frame
	if _music_requested(mood):
		var stream := await _finish_music_loop(buffer, mood)
		if stream != null:
			_bgm_cache[mood] = stream
	_composing = ""
	_request_music()


func _mix_drum(buffer: PackedFloat32Array, start: float, volume: float, kick: bool, rng: SmaRng) -> void:
	var first := int(start * SAMPLE_RATE)
	var duration := 0.16 if kick else 0.065
	var count := mini(roundi(duration * SAMPLE_RATE), buffer.size() - first)
	var phase := 0.0
	var low := 0.0
	for i in count:
		var time := float(i) / SAMPLE_RATE
		var envelope := minf(1.0, time / 0.004) * exp(-time * (26.0 if kick else 61.0))
		envelope *= minf(1.0, (duration - time) / 0.012)
		var sample: float
		if kick:
			phase += (47.0 + 58.0 * exp(-time * 36.0)) / SAMPLE_RATE
			sample = _osc(phase, "tri")
		else:
			var white := rng.range_float(-1.0, 1.0)
			low += (white - low) * 0.24
			sample = white - low
		buffer[first + i] += sample * envelope * volume


func _finish_music_loop(buffer: PackedFloat32Array, mood: String) -> AudioStreamWAV:
	var fade_samples := roundi(SAMPLE_RATE * LOOP_FADE_SECONDS)
	var count := buffer.size()
	# Prime the filter with the end of the buffer to keep it continuous at the seam.
	var filtered := 0.0
	for index in range(count - fade_samples, count):
		filtered += 0.42 * (buffer[index] - filtered)
	var data := PackedByteArray()
	data.resize(count * 2)
	for begin in range(0, count, 32768):
		if not _music_requested(mood):
			return null
		for index in range(begin, mini(begin + 32768, count)):
			filtered += 0.42 * (buffer[index] - filtered)
			buffer[index] = filtered
			var sample := filtered
			if index >= count - fade_samples:
				var offset := index - (count - fade_samples)
				sample = lerpf(sample, buffer[offset], float(offset) / float(fade_samples - 1))
			data.encode_s16(index * 2, _soft_pcm(sample))
		await get_tree().process_frame
	var stream := _wav(data, count, true)
	stream.loop_begin = fade_samples
	return stream


func _wav(data: PackedByteArray, sample_count: int, looped: bool) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	if looped:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = sample_count
	return stream


func set_music_mood(mood: String) -> void:
	_current_mood = mood if SCORES.has(mood) else "ambient"
	_request_music()


func _music_requested(mood: String) -> bool:
	return mood == _current_mood and not _muted and _music_volume > 0.0


func _request_music() -> void:
	if not _built or not _music_requested(_current_mood) or _current_mood.is_empty():
		return
	if _music_mood == _current_mood and _music.playing:
		return
	if _bgm_cache.has(_current_mood):
		_crossfade(_bgm_cache[_current_mood], _current_mood)
	elif _composing.is_empty():
		_compose_music(_current_mood)


func _crossfade(stream: AudioStreamWAV, mood: String) -> void:
	if _music_fade != null:
		_music_fade.kill()
	_music_tail.stop()
	var outgoing := _music
	_music = _music_tail
	_music_tail = outgoing
	_music_mood = mood
	_music.stream = stream
	_music.volume_linear = 0.0
	_music.play()
	_music_fade = create_tween().set_parallel(true)
	_music_fade.tween_property(_music, "volume_linear", 1.0, MUSIC_FADE_SECONDS)
	if outgoing.playing:
		_music_fade.tween_property(outgoing, "volume_linear", 0.0, MUSIC_FADE_SECONDS)
	_music_fade.chain().tween_callback(outgoing.stop)


func apply_settings(settings: Dictionary) -> void:
	_master = clampf(float(settings.get("masterVolume", 0.8)), 0.0, 1.0)
	_music_volume = clampf(float(settings.get("musicVolume", 0.22)), 0.0, 1.0)
	_ambient_volume = clampf(float(settings.get("ambientVolume", 0.35)), 0.0, 1.0)
	_sfx_volume = clampf(float(settings.get("sfxVolume", 0.75)), 0.0, 1.0)
	_muted = bool(settings.get("muted", false))
	if not _built:
		return
	_apply_volumes()
	_request_ambient()
	if _muted or _sfx_volume <= 0.001 or _master <= 0.001:
		stop_talk_blip()
	if _muted or _music_volume <= 0.0:
		_music.stop()
		_music_tail.stop()
	else:
		_request_music()


func _apply_volumes() -> void:
	var master_db := linear_to_db(maxf(0.0001, _master)) if not _muted else -80.0
	AudioServer.set_bus_volume_db(0, master_db)
	var music_bus := AudioServer.get_bus_index("Music")
	if music_bus >= 0:
		AudioServer.set_bus_volume_db(music_bus, linear_to_db(maxf(0.0001, _music_volume)))
	var ambient_bus := AudioServer.get_bus_index("Ambient")
	if ambient_bus >= 0:
		AudioServer.set_bus_volume_db(ambient_bus, linear_to_db(maxf(0.0001, _ambient_volume)))
	var sfx_bus := AudioServer.get_bus_index("SFX")
	if sfx_bus >= 0:
		AudioServer.set_bus_volume_db(sfx_bus, linear_to_db(maxf(0.0001, _sfx_volume)))


func play(sound: String) -> void:
	if not _built or _voices.is_empty():
		return
	if sound == "day_close":
		_close_cue_until = Time.get_ticks_msec() + 480
	elif sound == "market_open_bell":
		var remaining := _close_cue_until - Time.get_ticks_msec()
		if remaining > 0:
			get_tree().create_timer(float(remaining) / 1000.0).timeout.connect(_play_clip.bind(sound))
			return
	_play_clip(sound)


func _play_clip(sound: String) -> void:
	var resolved := sound
	if SmaUiTheme.is_pixel() and sound == "fill":
		resolved = "pixel_coin"
	var stream: Variant = _streams.get(resolved, _streams.get(sound, null))
	if stream == null:
		return
	var player := _voices[_voice_index]
	_voice_index = (_voice_index + 1) % _voices.size()
	player.stream = stream
	player.pitch_scale = 1.0
	if sound == "streak_up" and is_inside_tree():
		var host := get_node_or_null("/root/Game")
		if host: player.pitch_scale += minf(0.40, maxf(0,float(host.career.get("winStreak",0))-2)*0.06)
	player.play()


func play_click() -> void:
	play("pixel_click" if SmaUiTheme.is_pixel() else "click")


func _take_talk_slot(now: int) -> bool:
	if now - _last_talk_ms < TALK_BLIP_MIN_MS:
		return false
	_last_talk_ms = now
	return true


func play_talk_blip(char_id: String = "") -> void:
	if not _built or _muted or _sfx_volume <= 0.001 or _master <= 0.001 \
			or DisplayServer.get_name() == "headless" or not _take_talk_slot(Time.get_ticks_msec()):
		return
	_talk_player.stream = _streams.get("talk_" + char_id, _streams["talk_default"])
	_talk_player.pitch_scale = TALK_PITCH[_talk_step]
	_talk_step = (_talk_step + 1) % TALK_PITCH.size()
	_talk_player.play()


func stop_talk_blip() -> void:
	if is_instance_valid(_talk_player):
		_talk_player.stop()
