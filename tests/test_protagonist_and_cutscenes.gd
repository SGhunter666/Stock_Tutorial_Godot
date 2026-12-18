extends "res://tests/test_base.gd"


func run() -> void:
	eq(SmaProtagonist.origin_ids().size(),3,"three backgrounds")
	for id in SmaProtagonist.ORIGINS:
		var p := SmaProtagonist.create_state(id)
		p.noteStage = 3
		p.cutscenesSeen.append("opening_prologue")
		check(SmaProtagonist.is_valid(p),"valid origin")
		eq(SmaCareer.normalize_state(JSON.parse_string(JSON.stringify({"protagonist":p}))).protagonist,p,"career restores origin")
	check(not SmaProtagonist.is_valid({"noteStage":99}),"reject bad profile")
	eq(SmaProtagonist.normalize_state({"originId":"bad","cutscenesSeen":4}),SmaProtagonist.create_state(),"safe defaults")
	var chars:Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/stories/characters.json"))
	check(ResourceLoader.exists(chars.protagonist.pixelPortrait),"portrait imported")
	var film:Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/opening_prologue.json"))
	eq(film.shots.size(),4,"four shots")
	for shot in film.shots:
		check(shot.scene in SmaPixelCgStage.SUPPORTED_SCENES,"known scene")
		for line in shot.lines:
			check(line.text.zh_CN!="" and line.text.en!="","bilingual")
	check("ending_crisis_survivor" in SmaEndgame.normalize_legacy({"unlockedEndings":["steady_apprentice"]}).unlockedCutscenes,"migrate shared film")
	_check_cinema_assets(chars)


func _check_cinema_assets(characters: Dictionary) -> void:
	describe("Cinema plates and storyboards")
	var root := "res://assets/cg/"
	var plates := {}
	var total := 0
	for file in DirAccess.get_files_at(root):
		if file.get_extension() != "png":
			continue
		var path := root + file
		plates[path] = false
		check(ResourceLoader.exists(path), "imported " + file)
		var data := FileAccess.get_file_as_bytes(path)
		var image := Image.new()
		eq(image.load_png_from_buffer(data), OK, "decodable PNG " + file)
		eq(image.get_size(), Vector2i(320, 180), "cinema resolution " + file)
		eq(image.get_format(), Image.FORMAT_RGB8, "RGB plate " + file)
		var bytes := data.size()
		check(bytes > 0 and bytes < 65000, "cinema file budget " + file)
		total += bytes
	eq(plates.size(), 24, "eleven cinema, seven character, four main and two Season 2 plates")
	check(total < 1200000, "total cinema PNG budget")
	for spec in SmaProtagonist.MAIN_CGS:
		var path := SmaProtagonist.main_cg(spec.id)
		var story: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/stories/%s.json" % spec.storyId))
		check(plates.has(path) and story.nodes.values().any(func(n): return n.get("cg","")==path), "linked still "+spec.id)
		plates[path] = true
	for spec in SmaProtagonist.SEASON2_CGS:
		var path := SmaProtagonist.season2_cg(spec.id)
		var story: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/stories/%s.json" % spec.storyId))
		check(plates.has(path) and story.nodes.values().any(func(n): return n.get("cg","")==path), "linked Season 2 still "+spec.id)
		plates[path] = true
	for spec in SmaDeskBonds.CHARACTERS:
		var path := SmaProtagonist.character_cg(spec.id)
		var story: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/stories/%s.json" % spec.storyId))
		check(plates.has(path) and story.nodes.values().any(func(n): return n.get("cg","")==path), "linked CG "+spec.id)
		plates[path] = true
	check(not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("res://generated_images")),
		"discard unprocessed originals")
	for chapter in SmaPixelCgStage.CHAPTER_PLATES:
		check(plates.has(root + chapter + ".png"), "chapter background " + chapter)
	eq(SmaPixelCgStage.CHAPTER_PLATES.size(), 5, "chapter backgrounds")
	eq(SmaProtagonist.FILMS.size(), 8, "gallery size")
	var posters := {}
	for id in SmaProtagonist.FILMS:
		var path := "res://data/cutscenes/%s.json" % id
		var item: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		eq(item.id, id, "gallery " + id)
		var opening: bool = id == "opening_prologue"
		if not opening:
			check(item.shots.size() >= 2 and item.shots.size() <= 3, "multi-shot " + id)
		_check_caption(item.title, id)
		var count := 0
		var film_images := {}
		for shot in item.shots:
			check(shot.scene in SmaPixelCgStage.SUPPORTED_SCENES, "known scene " + id)
			var image_path: String = shot.get("image", "")
			check(plates.has(image_path), "linked background " + id)
			if plates.has(image_path):
				plates[image_path] = true
				film_images[image_path] = true
			check(not shot.lines.is_empty(), "lines in " + id)
			for line in shot.lines:
				count += 1
				_check_caption(line.text, id)
				if line.has("character"):
					var actor: Dictionary = characters.get(line.character, {})
					check(actor.has("pixelPortrait") and ResourceLoader.exists(actor.pixelPortrait), "actor in " + id)
				for variant in line.get("origins", {}).values():
					_check_caption(variant, id)
				for variant in line.get("presets", {}).values():
					_check_caption(variant, id)
		var poster := String(item.get("poster", item.shots[0].get("image", "")))
		check(plates.has(poster) and film_images.has(poster), "valid gallery poster " + id)
		posters[poster] = true
		if not opening:
			check(count >= 5 and count <= 7, "dialogue length " + id)
	eq(posters.size(), SmaProtagonist.FILMS.size(), "distinct gallery posters")
	for path in plates:
		check(plates[path], "used background " + path)


func _check_caption(entry: Dictionary, id: String) -> void:
	for language in ["zh_CN", "en"]:
		var text := String(entry.get(language, "")).strip_edges()
		check(not text.is_empty(), "caption %s %s" % [id, language])
		for index in text.length():
			var cp := text.unicode_at(index)
			if cp > 0xffff or cp == 0xfe0f or cp == 0x26a0:
				check(false, "unsupported glyph in " + id)
				break
