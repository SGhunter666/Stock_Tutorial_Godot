extends "res://tests/test_base.gd"

const Audio := preload("res://app/audio.gd")


func run() -> void:
	describe("V25 portrait rigs and scene plates")
	eq(SmaPortraitAnimator.RIGS.size(),8,"eight rigs")
	for id in SmaPortraitAnimator.RIGS:
		var tex := load("res://assets/portraits/pixel/%s.png" % id) as Texture2D
		eq(tex.get_size(),Vector2(192,256),id)
		var animator := SmaPortraitAnimator.new()
		animator.configure(id,tex)
		var skin: Color = animator._skin_cache[id]
		check(skin.r > skin.b+0.08 and skin.get_luminance() > 0.32,"warm skin " + id)
		animator.free()
	eq(SmaPortraitAnimator.resolve_mood("rival_margin_call",""),"shock","shock")
	eq(SmaPortraitAnimator.resolve_mood("duel",""),"smirk","smirk")
	eq(load("res://assets/portraits/protagonist.png").get_size(),Vector2(480,640),"portrait")
	eq(SmaProtagonist.MAIN_CGS.size(),4,"four plates")
	var story := SmaStoryService.new()
	check(story.load_content(),"stories")
	for id in ["ch1_wang_enters","wang_letter","rival_margin_call","ch3_protagonist_past",
			"ch4_aftermath_verdict","graduation","graduation_unfunded"]:
		var path := SmaProtagonist.main_cg(SmaProtagonist.main_still(id))
		var file := FileAccess.open(path,FileAccess.READ)
		check(file != null and file.get_length() <= 55*1024,path)
		eq(load(path).get_size(),Vector2(320,180),id)
		story.seen[id] = true
		check(story.start_replay(id),"replay "+id)
		var found := false
		for i in 48:
			if not story.is_active(): break
			var view := story.current_view()
			if view.cg == path: found = true
			if view.type == "choice": story.choose(view.choices[0].index)
			else: story.advance()
		check(found,"reachable "+id)
	var old := SmaEndgame.normalize_legacy({"runs":[{"chapter":2}]},{"graduation_unfunded":true})
	eq(old.unlockedMainCgs,["main_graduation_hearing","main_wang_mandate","main_gu_margin_call"],"backfill")
	for i in 2:
		var saved := SmaEndgame.normalize_legacy(JSON.parse_string(JSON.stringify(old)))
		eq(saved.unlockedMainCgs,old.unlockedMainCgs,"stable unlocks")
		old = saved
	eq(SmaEndgame.normalize_legacy({}).unlockedMainCgs,[],"empty old profile")
	describe("V25 music and effects")
	eq(Audio.resolve_mood(true,false,true,false,""),"pixel_title","title")
	eq(Audio.resolve_mood(true,true,true,true,"challenges",true),"pixel_crisis","crisis first")
	eq(Audio.resolve_mood(true,true,false,false,"challenges",true),"pixel_duel","duel")
	eq(Audio.resolve_mood(true,true,false,false,"quant"),"pixel_quant","lab")
	eq(Audio.resolve_mood(true,true,false,false,"market"),"pixel_session","session")
	eq(Audio.resolve_mood(true,true,true,false,"market"),"pixel_calm","paused")
	var audio := Audio.new()
	audio._build_streams()
	for id in ["crisis_klaxon","duel_gong","card_flip","stamp_slam"]:
		var clip: AudioStreamWAV = audio._streams[id]
		check(id in Audio.SFX_KEYS and clip.get_length()>0 and clip.instantiate_playback()!=null,id)
		check(clip.data.count(0)<clip.data.size(),"non-silent "+id)
	for id in ["pixel_title","pixel_duel"]:
		var notes := Audio.music_bar(id,0)
		var buffer := PackedFloat32Array()
		buffer.resize(Audio.SAMPLE_RATE)
		audio._mix_note(buffer,Audio._pitch(notes.melody[0][1]),0,0.4,0.1,Audio.SCORES[id].lead)
		var wave := audio._pack_buffer(buffer,false)
		check(wave.data.count(0)<wave.data.size(),id)
	audio.free()
