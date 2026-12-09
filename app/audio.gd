## Procedural audio service. Synthesizes both calm modern ambient pads and
## authentic 16-bit PC-98 FM / pulse / triangle chiptune BGM loops + arcade SFX
## at runtime without external binary audio assets.
extends Node

const SAMPLE_RATE := 22050
const SFX_VOICES := 8
const MUSIC_FADE_SECONDS := 0.22
const LOOP_FADE_SECONDS := 0.02
const SFX_KEYS := [
	"click", "pixel_click", "pixel_coin", "pixel_coffee", "fill", "reject",
	"day_close", "achievement", "promotion", "margin_call", "story", "alert",
	"quiz_pass", "quiz_fail", "crisis_alarm",
	"headline_crisis", "headline_bull", "headline_wave", "headline_milestone",
	"prestige_buy", "mandate_sign", "mandate_payout",
	"fund_event_open", "fund_event_win",
	"award_fanfare", "ending_seal",
	"skill_cast", "bond_chime",
	"mindset_calm", "hedge_exec", "visitor_knock", "cat_purr",
	"ipo_bell", "duel_gong", "auction_chime",
]

# Each of the A, B and C phrases is four bars. The same A phrase returns
# after B, while C resolves to the opening harmony.
const SCORES := {
	"pixel_session": {
		"barSeconds": 2.2, "wave": "fm", "lead": "pulse", "drive": 0.8,
		"phrases": [[0, 1, 2, 3], [4, 0, 5, 3], [2, 5, 4, 3]],
	},
	"pixel_calm": {
		"barSeconds": 2.9, "wave": "fm", "lead": "tri", "drive": 0.4,
		"phrases": [[4, 0, 6, 1], [2, 6, 0, 3], [7, 2, 3, 4]],
	},
	"pixel_crisis": {
		"barSeconds": 2.0, "wave": "tri", "lead": "fm", "drive": 1.0,
		"phrases": [[4, 7, 2, 5], [6, 4, 1, 5], [2, 7, 6, 5]],
	},
	"ambient": {
		"barSeconds": 3.2, "wave": "sine", "lead": "sine", "drive": 0.12,
		"phrases": [[4, 0, 6, 3], [7, 0, 1, 6], [2, 4, 0, 3]],
	},
}
const CHORDS := [
	[174.61, 220.00, 261.63, 329.63], # Fmaj7
	[164.81, 196.00, 246.94, 293.66], # Em7
	[146.83, 174.61, 220.00, 261.63], # Dm7
	[196.00, 246.94, 293.66, 349.23], # G7
	[220.00, 261.63, 329.63, 392.00], # Am7
	[164.81, 207.65, 246.94, 293.66], # E7
	[130.81, 164.81, 196.00, 246.94], # Cmaj7
	[116.54, 146.83, 174.61, 220.00], # B-flat maj7
]

var _streams: Dictionary = {}
var _bgm_cache: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _voice_index := 0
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


static func resolve_mood(is_pixel: bool, started: bool, paused: bool,
		crisis: bool, screen: String) -> String:
	if not is_pixel:
		return "ambient"
	if crisis:
		return "pixel_crisis"
	if not started or paused or screen in ["academy", "story", "glossary", "settings", "replay"]:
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
	if _music_fade != null:
		_music_fade.kill()
	for player in [_music, _music_tail]:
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
	for bus_name in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		var index := AudioServer.bus_count
		AudioServer.add_bus(index)
		AudioServer.set_bus_name(index, bus_name)
		AudioServer.set_bus_send(index, "Master")


func _build() -> void:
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
	_streams["reject"] = _tone(150.0, 0.20, 0.16, 0.005, 0.18)
	_streams["day_close"] = _chip_sequence([
		{"freq": 523.25, "start": 0.0, "duration": 0.14, "volume": 0.13, "wave": "fm"},
		{"freq": 659.25, "start": 0.12, "duration": 0.14, "volume": 0.13, "wave": "fm"},
		{"freq": 783.99, "start": 0.24, "duration": 0.24, "volume": 0.14, "wave": "fm"},
	])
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
	_streams["duel_gong"] = _chip_sequence([
		{"freq": 146.83, "start": 0.00, "duration": 0.28, "volume": 0.15, "wave": "fm"},
		{"freq": 220.00, "start": 0.03, "duration": 0.24, "volume": 0.13, "wave": "tri"},
		{"freq": 440.00, "start": 0.16, "duration": 0.08, "volume": 0.13, "wave": "pulse"},
		{"freq": 587.33, "start": 0.23, "duration": 0.16, "volume": 0.14, "wave": "pulse"},
	])
	_streams["auction_chime"] = _chip_sequence([
		{"freq": 880.00, "start": 0.00, "duration": 0.05, "volume": 0.12, "wave": "pulse"},
		{"freq": 880.00, "start": 0.08, "duration": 0.05, "volume": 0.12, "wave": "pulse"},
		{"freq": 1318.51, "start": 0.16, "duration": 0.18, "volume": 0.14, "wave": "fm"},
	])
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
	_built = true


func _osc(phase: float, wave: String) -> float:
	var p := fposmod(phase, 1.0)
	match wave:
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


func _pack_buffer(buffer: PackedFloat32Array, looped: bool) -> AudioStreamWAV:
	var count := buffer.size()
	var data := PackedByteArray()
	data.resize(count * 2)
	for index in count:
		var value := int(clampf(buffer[index], -1.0, 1.0) * 32767.0)
		data[index * 2] = value & 0xFF
		data[index * 2 + 1] = (value >> 8) & 0xFF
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


static func music_duration(mood: String) -> float:
	return float(SCORES.get(mood, SCORES["ambient"])["barSeconds"]) * 16.0


func _compose_music(mood: String) -> void:
	_composing = mood
	await get_tree().process_frame
	var score: Dictionary = SCORES[mood]
	var bar_seconds := float(score["barSeconds"])
	var drive := float(score["drive"])
	var buffer := PackedFloat32Array()
	buffer.resize(roundi(music_duration(mood) * SAMPLE_RATE))
	var bar := 0
	for phrase in [0, 1, 0, 2]:
		for chord_index in score["phrases"][phrase]:
			if not _music_requested(mood):
				_composing = ""
				_request_music()
				return
			var chord: Array = CHORDS[chord_index]
			var start := float(bar) * bar_seconds
			for freq: float in chord:
				_mix_note(buffer, freq, start, bar_seconds * 0.88,
					0.022, score["wave"], 0.045 + (1.0 - drive) * 0.15, 0.32)
				await get_tree().process_frame
			_arrange_bar(buffer, chord, start, bar_seconds, drive, phrase, bar, score["lead"])
			bar += 1
			await get_tree().process_frame
	if _music_requested(mood):
		var stream := await _finish_music_loop(buffer, mood)
		if stream != null:
			_bgm_cache[mood] = stream
	_composing = ""
	_request_music()


func _arrange_bar(buffer: PackedFloat32Array, chord: Array, start: float, seconds: float,
		drive: float, phrase: int, bar: int, lead_wave: String) -> void:
	var eighth := seconds * 0.125
	var root := float(chord[0]) * 0.5
	_mix_note(buffer, root, start, eighth * 2.2, 0.048, "tri")
	if drive > 0.2:
		_mix_note(buffer, float(chord[2]) * 0.5, start + eighth * 3.0, 0.18, 0.032, "tri")
		_mix_note(buffer, root, start + eighth * 5.0, 0.16, 0.038, "tri")
	if drive > 0.7:
		_mix_note(buffer, root, start + eighth * 7.0, 0.13, 0.026, "pulse")
	var motif: Array = [[0, 2, 3], [2, 1, 0], [3, 1, 2]][phrase]
	_mix_note(buffer, float(chord[motif[0]]) * 2.0, start + eighth, eighth * 1.6,
		0.022, lead_wave)
	if bar % 4 != 3:
		_mix_note(buffer, float(chord[motif[1]]) * 2.0, start + eighth * 4, eighth * 1.15,
			0.017, lead_wave)
	if phrase != 0 and bar % 2 == 0:
		_mix_note(buffer, float(chord[motif[2]]), start + eighth * 6.0, eighth * 1.6,
			0.016, "sine", 0.07, 0.11)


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
			var value := roundi(clampf(sample, -1.0, 1.0) * 32767.0)
			data.encode_s16(index * 2, value)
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
	_sfx_volume = clampf(float(settings.get("sfxVolume", 0.75)), 0.0, 1.0)
	_muted = bool(settings.get("muted", false))
	if not _built:
		return
	_apply_volumes()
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
	var sfx_bus := AudioServer.get_bus_index("SFX")
	if sfx_bus >= 0:
		AudioServer.set_bus_volume_db(sfx_bus, linear_to_db(maxf(0.0001, _sfx_volume)))


func play(sound: String) -> void:
	if not _built or _voices.is_empty():
		return
	var resolved := sound
	if SmaUiTheme.is_pixel() and sound == "fill":
		resolved = "pixel_coin"
	var stream: Variant = _streams.get(resolved, _streams.get(sound, null))
	if stream == null:
		return
	var player := _voices[_voice_index]
	_voice_index = (_voice_index + 1) % _voices.size()
	player.stream = stream
	player.play()


func play_click() -> void:
	play("pixel_click" if SmaUiTheme.is_pixel() else "click")
