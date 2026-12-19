extends "res://tests/test_base.gd"

const Audio := preload("res://app/audio.gd")
const PLATFORMS := ["Windows Desktop", "macOS", "Web", "Linux"]
const LICENSES := ["THIRD_PARTY_LICENSES.txt", "assets/fonts/OFL.txt"]


func run() -> void:
	var service := Audio.new()
	_scores(service)
	_ambient(service)
	service.free()
	_saved_volume()
	_export_presets(_inventory())
	_locales()


func _scores(service: Node) -> void:
	describe("32-bar arrangements and PCM headroom")
	eq(Audio.SCORES.size(), 10, "score count")
	for mood in Audio.SCORES:
		var score: Dictionary = Audio.SCORES[mood]
		var duration := Audio.music_duration(mood)
		eq(duration, score.barSeconds * 32.0, mood)
		check(duration >= 60.0 and duration <= 90.0, mood + " duration")
		for i in 32:
			var bar := Audio.music_bar(mood, i)
			var tag := "%s bar %d" % [mood,i]
			eq(bar.section, ["verse","verse","verse","chorus","bridge","verse","chorus","turnaround"][i/4], tag)
			check(not bar.harmony.is_empty() and not bar.bass.is_empty() and not bar.melody.is_empty(), tag)
			eq(bar.arp.is_empty(), bar.section == "bridge", tag + " arp")
			eq(not bar.fill.is_empty(), i in [15,31], tag + " drum roll")
			for step in bar.arp:
				check(step[0] >= 0 and step[0] < 8 and is_finite(step[1]) and step[2] > 0, tag + " playable arp")
		check(Audio.music_bar(mood, 32) == Audio.music_bar(mood, 0), mood + " wraps")
		# Deliberately overload a real chorus chord to exercise the PCM limiter.
		var samples := PackedFloat32Array()
		samples.resize(4096)
		for note in Audio.music_bar(mood,24).harmony:
			service._mix_note(samples, Audio._pitch(note), 0, 0.18, 1.5, score.lead)
		var pcm: PackedByteArray = service._pack_buffer(samples,false).data
		var peak := 0
		var finite := true
		for i in samples.size():
			finite = finite and is_finite(samples[i])
			peak = maxi(peak, absi(pcm.decode_s16(i * 2)))
		check(finite and peak > 1000 and peak < 32767, mood + " finite unclipped PCM")
	for cue in ["market_open_bell","day_close"]:
		var dry := Audio.market_bell_notes(cue)
		var hall := Audio._hall_reflections(dry)
		check(hall.size() > dry.size() and service._chip_sequence(hall).get_length() >
			service._chip_sequence(dry).get_length(), cue + " hall decay")
	eq(Audio._soft_pcm(NAN), 0, "invalid samples become silent")
	eq(Audio._soft_pcm(20), -Audio._soft_pcm(-20), "limiter symmetry")


func _render(service: Node, id: String) -> AudioStreamWAV:
	var loop := Audio.AmbientLoop.new(id)
	while not loop.render_block(): pass
	return loop.finish(service)


func _ambient(service: Node) -> void:
	describe("Ambient routing and deterministic loops")
	eq(Audio.resolve_ambient(true,false,true,false,"start"), "harbor_dawn", "title")
	eq(Audio.resolve_ambient(true,true,false,false,"trade"), "floor_hum", "active")
	eq(Audio.resolve_ambient(true,true,true,false,"trade"), "", "pause")
	eq(Audio.resolve_ambient(true,true,false,false,"academy"), "", "reading")
	eq(Audio.resolve_ambient(true,true,true,true,"trade"), "storm_rain", "margin call")
	eq(Audio.resolve_ambient(true,true,true,false,"apex"), "harbor_dawn", "penthouse")
	eq(Audio.resolve_ambient(false,true,false,true,"trade"), "", "classic")
	eq(Audio.resolve_ambient(true,true,false,true,"trade","",true), "", "muted")
	eq(Audio.resolve_ambient(true,true,false,false,"trade","",false,0.0), "", "zero volume")
	for id in ["rival_margin_call","crisis_eve","ch3_storm_gathering","black_friday","black_friday_storm"]:
		eq(Audio.resolve_ambient(true,true,true,false,"story",id), "storm_rain", id)
	for id in ["epilogue","s2_apex_summit"]:
		eq(Audio.resolve_ambient(true,true,true,false,"story",id), "harbor_dawn", id)
	eq(Audio.AMBIENT_MOODS, ["floor_hum","storm_rain","harbor_dawn"], "room sound list")
	for id in Audio.AMBIENT_MOODS:
		var stream := _render(service,id)
		var data := stream.data
		eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD, id)
		eq(stream.loop_begin, 0, id)
		eq(stream.loop_end, data.size()/2, id)
		check(stream.get_length() >= 6 and stream.get_length() <= 8, id + " length")
		check(data == _render(service,id).data, id + " reproducible")
		var peak := 0
		for i in range(0,data.size(),2):
			peak = maxi(peak, absi(data.decode_s16(i)))
		check(peak > 100 and peak < 32767, id + " level")
		check(absi(data.decode_s16(0) - data.decode_s16(data.size()-2)) < 0.05*32767, id + " smooth seam")


func _saved_volume() -> void:
	describe("Version 1 preference migration")
	var host := Node.new()
	var payload := {"version":1, "exchange":SmaExchange.new("v29-save",100000).to_dict(true), "settings":{}}
	var decoded := SmaSaveCodec.decode(host,payload,1,"APLA")
	eq(decoded.get("settings",{}).get("ambientVolume"), 0.35, "legacy default")
	check(payload.settings.is_empty(), "reading a legacy save leaves its source intact")
	for value in [0.0,0.65,1.0]:
		payload.settings.ambientVolume = value
		var restored: Dictionary = SmaSaveCodec.parse_payload(JSON.stringify(payload))
		decoded = SmaSaveCodec.decode(host,restored,1,"APLA")
		eq(decoded.get("settings",{}).get("ambientVolume"), value, "round trip")
	payload.settings.ambientVolume = "invalid"
	check(SmaSaveCodec.decode(host,payload,1,"APLA").is_empty(), "invalid volume rejected")
	host.free()


func _walk(dir: String, paths: Array[String]) -> void:
	var root := "res://" + dir
	for file in DirAccess.get_files_at(root):
		var path := dir.path_join(file)
		check(not file.ends_with(".tmp"), "temporary file " + path)
		if dir.get_slice("/",0) in ["data","locales","assets"] and not file.begins_with("."):
			paths.append(path)
	for folder in DirAccess.get_directories_at(root):
		if folder in [".git",".godot","build",".screenshots",".trae",".trae-html-share-packages"]: continue
		var path := dir.path_join(folder)
		check(not (folder.to_lower().contains("imagegen") or folder in ["tmp",".tmp","_tmp","temp"]
			or folder.begins_with("tmp_")), "temporary generation directory " + path)
		_walk(path,paths)


func _json(path: String) -> Dictionary:
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://" + path))
	check(value is Dictionary, "valid " + path)
	return value if value is Dictionary else {}


func _inventory() -> Array[String]:
	describe("Runtime asset inventory")
	var paths: Array[String] = ["THIRD_PARTY_LICENSES.txt"]
	_walk("",paths)
	var stories: Array = _json("data/stories/manifest.json").stories
	eq(stories.size(),42,"story count")
	for name in stories + ["manifest.json","characters.json","triggers.json"]:
		check(paths.has("data/stories/"+name) and stories.count(name) <= 1, name)
	for id in SmaProtagonist.FILMS:
		check(paths.has("data/cutscenes/"+id+".json"), id)
	for id in ["black_friday","opening_gap"]:
		check(paths.has("data/scenarios/"+id+".json"), id)
	for scenario in _json("data/history/catalog.json").scenarios:
		check(paths.has("data/history/"+scenario.fileName+".gz"),scenario.id)
	for px in [10,12]:
		check(paths.has("assets/fonts/fusion-pixel-%dpx-proportional-zh_hans.ttf" % px),"pixel font")
	for path in LICENSES:
		check(paths.has(path), path)
	for size in [144,180,192,512]:
		check(paths.has("assets/icons/pwa_%d.png" % size),"PWA icon %d" % size)
	var counts := {"data/stories/*.json":45, "data/cutscenes/*.json":8, "data/scenarios/*.json":2,
		"data/history/*.json.gz":8, "assets/cg/*.png":24, "assets/portraits/pixel/*.png":8,
		"assets/fonts/*.ttf":2, "locales/*.json":2}
	for pattern in counts:
		eq(paths.filter(func(path): return path.match(pattern)).size(),counts[pattern],pattern)
	for path in paths:
		check(FileAccess.get_size("res://"+path)>0,"empty asset " + path)
		if path.get_extension() in ["png","ttf"]:
			check(paths.has(path+".import"),"missing import " + path)
	return paths


func _matches(path: String, filters: String) -> bool:
	for pattern in filters.split(",",false):
		var glob := pattern.strip_edges().trim_prefix("res://")
		if path.matchn(glob) or path.get_file().matchn(glob): return true
	return false


func _export_presets(paths: Array[String]) -> void:
	describe("Four release presets, archives and Web PWA")
	var config := ConfigFile.new()
	eq(config.load("res://export_presets.cfg"), OK, "presets parse")
	var version := String(ProjectSettings.get_setting("application/config/version")).trim_prefix("v")
	eq(version, "2.9.0", "project release")
	var script := FileAccess.get_file_as_string("res://tools/export_release.sh")
	var platforms := []
	for section in config.get_sections():
		if section.ends_with(".options"): continue
		var platform: String = config.get_value(section,"platform","")
		platforms.append(platform)
		eq(config.get_value(section,"name"),platform,platform+" export name")
		check(('--export-release "' + platform + '"') in script, platform+" preset invoked")
		eq(config.get_value(section,"export_filter"),"all_resources",platform)
		var options := section + ".options"
		# Linux and Web inherit application/config/version from project.godot.
		if platform == "Windows Desktop":
			for field in ["file_version","product_version"]:
				eq(config.get_value(options,"application/"+field),version+".0",field)
		elif platform == "macOS":
			for field in ["short_version","version"]:
				eq(config.get_value(options,"application/"+field),version,field)
		else:
			eq(config.get_value(options,"application/version",version),version,platform)
		if platform == "Web":
			var pwa := "progressive_web_app/"
			eq(config.get_value(options,pwa+"enabled"),true,"PWA enabled")
			eq(config.get_value(options,pwa+"display"),1,"standalone")
			eq(config.get_value(options,pwa+"orientation"),0,"any orientation")
			for size in [144,180,512]:
				eq(config.get_value(options,pwa+"icon_%dx%d" % [size,size]),"res://assets/icons/pwa_%d.png" % size,"PWA icon")
		var exclude: String = config.get_value(section,"exclude_filter","")
		var include: String = config.get_value(section,"include_filter","")
		for path in paths:
			check(not _matches(path,exclude),platform+" excludes "+path)
			if path in LICENSES or path.ends_with(".json.gz"):
				check(_matches(path,include),platform+" missing explicit include "+path)
	eq(platforms.size(),4,"exactly four presets")
	for platform in PLATFORMS: check(platform in platforms, platform)
	var release := FileAccess.get_file_as_string("res://.github/workflows/release.yml")
	var web := FileAccess.get_file_as_string("res://.github/workflows/deploy-web.yml")
	for job in [release,web]:
		for required in ['GODOT_VERSION: "4.7.2"',"web_nothreads_release.zip","tests/run_tests.gd","tests/integration.tscn"]:
			check(required in job,"workflow missing "+required)
	for template in ["macos.zip","windows_release_x86_64.exe","linux_release.x86_64","dist --with-linux"]:
		check(template in release, template)
	for suffix in ["windows_x64","macos_universal","linux_x86_64","web_html5"]:
		check(("_"+suffix+".zip") in script and ("}}_"+suffix+".zip") in release, suffix+" archive")
	check("config\\/version" in script and "config\\/version" in release,"archive and tag use project version")
	check("tools/finalize_web_pwa.py" in script and "tools/finalize_web_pwa.py build/web" in web,"both finalize PWA")
	print("V29 EXPORT ",platforms," · ",paths.size()," runtime paths checked per preset")


func _locales() -> void:
	describe("Soundscape localization")
	var zh := _json("locales/zh_CN.json")
	var en := _json("locales/en.json")
	check(zh.size() == en.size() and en.has_all(zh.keys()), "identical key sets")
	for px in [10,12]:
		var font := load("res://assets/fonts/fusion-pixel-%dpx-proportional-zh_hans.ttf" % px) as FontFile
		for key in ["settings.ambientVolume","settings.audioSubtitle"]:
			check(zh.has(key) and en.has(key),key)
			for c in String(zh.get(key,"")) + String(en.get(key,"")) + "★":
				var code: int = c.unicode_at(0)
				check(code < 65536 and code not in [0xfe0f,0x26a0,0x26a1] and font.has_char(code),
					"%dpx missing glyph %s in %s" % [px,c,key])
