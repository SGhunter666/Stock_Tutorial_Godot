class_name SmaCutscenePlayer
extends Control

signal finished(id:String, skipped:bool)
var stage := SmaPixelCgStage.new()
var caption: Label
var speaker: Label
var title: Label
var dots: Label
var portrait := TextureRect.new()
var shots := []
var index := 0
var line_index := 0
var ticks := 0.0
var voice := ""
var stamp_pending := false
var content := VBoxContainer.new()
var next: Button
var credits: CenterContainer
var poster: Control


func _ready() -> void:
	z_index = 88
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color("#040712")
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(content)
	content.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	content.offset_left = 14
	content.offset_right = -14
	content.offset_top = 9
	content.offset_bottom = -9
	var top := SmaKit.hbox(5)
	content.add_child(top)
	title = SmaKit.wrapped("",16,Color("#ffda8d"))
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(title)
	top.add_child(SmaKit.button(I18n.t("cg.skip"),skip))
	stage.size_flags_vertical = SIZE_EXPAND_FILL
	content.add_child(stage)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",SmaPixelArt.card_box(Color("#101c32"),Color("#7997bd"),Color("#020712"),9,false))
	content.add_child(panel)
	var row := SmaKit.hbox(12)
	panel.add_child(row)
	portrait.custom_minimum_size = Vector2(64,84)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = TEXTURE_FILTER_NEAREST
	row.add_child(portrait)
	var text_box := SmaKit.vbox(4)
	text_box.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(text_box)
	speaker = SmaKit.wrapped("",14,Color("#6defce"))
	caption = SmaKit.wrapped("",16,Color.WHITE)
	text_box.add_child(speaker)
	text_box.add_child(caption)
	var bottom := SmaKit.hbox()
	content.add_child(bottom)
	dots = SmaKit.label("",14,Color("#ffcd85"))
	bottom.add_child(dots)
	bottom.add_child(SmaKit.hspacer())
	next = SmaKit.button(I18n.t("cg.next"),advance,true)
	bottom.add_child(next)
	for item in [title, speaker, caption, dots]:
		item.add_theme_color_override("font_shadow_color", Color("#030815"))
	Game.film_changed.connect(show_film)
	show_film(Game.film_id)


func show_film(id:String) -> void:
	if not is_inside_tree():
		return
	if is_instance_valid(credits):
		credits.queue_free()
		credits = null
	content.show()
	Sfx.stop_talk_blip()
	visible = id != ""
	if not visible:
		return
	next.text = I18n.t("cg.next")
	content.get_child(0).get_child(1).text = I18n.t("cg.skip")
	if id.begins_with("chapter_"):
		var n := int(id.right(1))
		title.text = I18n.t("cg.ch%d"%n)
		shots = [{"scene":"chapter_card","chapter":n,"sfx":"cg_bell_ring","lines":[{"text":I18n.t("cg.sub%d"%n)}]}]
	else:
		var film:Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/"+id+".json"))
		title.text = Game.localize(film.title)
		shots = film.shots
		Sfx.set_music_mood(film.bgmMood)
	show_shot(0)


func show_shot(i:int) -> void:
	index = i
	line_index = 0
	var shot:Dictionary = shots[index]
	stage.present(shot)
	stamp_pending = shot.get("sfx") == "cg_stamp" and not stage.frozen
	if not stamp_pending and shot.has("sfx"):
		Sfx.play(shot.sfx)
	if not stage.frozen:
		stage.modulate.a = 0
		create_tween().tween_property(stage,"modulate:a",1.0,0.35)
	else:
		stage.modulate.a = 1
	dots.text = "● ".repeat(i+1)+"○ ".repeat(shots.size()-i-1)
	show_line()


func show_line() -> void:
	var line:Dictionary = shots[index].lines[line_index]
	voice = line.get("character","")
	portrait.visible = voice != ""
	if portrait.visible:
		portrait.texture = load("res://assets/portraits/pixel/%s.png"%voice)
	speaker.text = Game.display_player_name() if voice=="protagonist" else (title.text if voice=="" else I18n.t("story.char.%s.name"%voice))
	var chosen: Variant = line.get("presets", {}).get(Game.current_preset_id(),
		line.get("origins", {}).get(Game.protagonist_origin(), line.text))
	caption.text = Game.localize(chosen)
	ticks = 0
	caption.visible_characters = -1 if stage.frozen else 0


func _process(delta:float) -> void:
	if not visible or is_instance_valid(credits):
		return
	if Game.film_id.begins_with("chapter_") and not stage.frozen and stage.elapsed>2.6:
		advance()
		return
	if stamp_pending and stage.elapsed>=1.2:
		stamp_pending = false
		Sfx.play("cg_stamp")
	if caption.visible_characters < 0:
		return
	ticks += delta*32
	var count := mini(int(ticks),caption.text.length())
	if count/2 > caption.visible_characters/2 and caption.text.substr(count-1,1).strip_edges()!="":
		Sfx.play_talk_blip(voice)
	caption.visible_characters = -1 if count>=caption.text.length() else count


func advance() -> void:
	Sfx.stop_talk_blip()
	if caption.visible_characters>=0:
		caption.visible_characters = -1
	elif line_index+1<shots[index].lines.size():
		line_index += 1
		show_line()
	elif index+1<shots.size():
		show_shot(index+1)
	else:
		if Game.is_ending_film():
			show_credits()
		else:
			finished.emit(Game.film_id,false)


func _input(event:InputEvent) -> void:
	if not visible or is_instance_valid(credits):
		return
	if event is InputEventKey and event.pressed:
		get_viewport().set_input_as_handled()
		if not event.echo:
			if event.keycode==KEY_ESCAPE:
				skip()
			elif event.keycode in [KEY_ENTER,KEY_SPACE,KEY_KP_ENTER]:
				advance()
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		if not next.get_global_rect().has_point(event.position) and not content.get_child(0).get_child(1).get_global_rect().has_point(event.position):
			get_viewport().set_input_as_handled()
			advance()


func skip() -> void:
	if Game.is_ending_film():
		show_credits()
	else:
		finished.emit(Game.film_id,true)


func show_credits() -> void:
	if is_instance_valid(credits):
		return
	content.hide()
	Sfx.play("cg_stamp")
	credits = CenterContainer.new()
	credits.name = "EndingCreditsOverlay"
	add_child(credits)
	credits.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = minf(size.x-32,600)
	panel.add_theme_stylebox_override("panel",SmaPixelArt.card_box(Color("#101c32"),Color("#ebbb64"),Color("#020712"),14,false))
	credits.add_child(panel)
	var box := SmaKit.vbox(8 if size.x < 480 else 12)
	panel.add_child(box)
	var ending := Game.current_ending()
	var snap := Game.ending_snapshot()
	var heading := I18n.t(ending.titleKey)
	if size.x < 480:
		heading = heading.replace(" · ", "\n")
	var seal := credit_line(box, "%s  /  %s" % [ending.tier, heading], 21, Color("#ffdb8e"))
	if ending.trueSeal:
		credit_line(box,I18n.t("ending.trueSeal"),15,Color("#ffd168"))
	var medal: Dictionary = SmaEndgame.ERA_MEDALS[Game.current_preset_id()]
	credit_line(box, "★  "+I18n.t(medal.titleKey)+"  ·  "+I18n.t("start.presetShort."+medal.id),14,Color(medal.colorHex)).name = "EraBadge"
	var route := "graduation" if Game.narrative.seen.has("graduation") else "graduation_unfunded"
	var identity := I18n.t("credits.origin", {
		"name": Game.display_player_name(),
		"origin": I18n.t(SmaProtagonist.origin_def(Game.protagonist_origin()).titleKey),
		"route": Game.localize(Game.narrative.stories[route].title),
	})
	credit_line(box, _wrap_credit_fields(identity), 14)
	var stats := I18n.t("credits.stats", {
		"day": maxi(1, int(snap.day) + 1),
		"equity": SmaFormat.money(snap.equity),
		"dd": SmaFormat.pct_plain(snap.maxDrawdownPct, 2),
	})
	credit_line(box, _wrap_credit_fields(stats), 15, Color("#87eddf")).name = "CreditStats"
	credit_line(box,I18n.t(ending.epilogueKey),14)
	# Propagate wrapped text height to the panel even when animation is disabled.
	var scroll := MarginContainer.new()
	scroll.name = "CreditRoll"
	scroll.clip_contents = true
	box.add_child(scroll)
	var cast := SmaKit.vbox(4)
	scroll.add_child(cast)
	var names := I18n.t("credits.cast")
	if size.x >= 480:
		names = names.replace("\n", " · ")
	credit_line(cast, names, 13, Color("#adc8ee"))
	credit_line(cast,I18n.t("credits.thanks"),14,Color("#ffdb8e"))
	box.add_child(SmaKit.button(I18n.t("credits.poster"),open_poster))
	var archive := SmaKit.button(I18n.t("credits.ng"), archive_and_exit)
	archive.name = "ArchiveCareer"
	archive.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(archive)
	box.add_child(SmaKit.button(I18n.t("credits.stay"),func():finished.emit(Game.film_id,false),true))
	if not Game.settings.reducedMotion:
		credits.modulate.a = 0
		credits.create_tween().tween_property(credits,"modulate:a",1.0,0.4)
		seal.scale = Vector2(1.3,1.3)
		seal.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(seal,"scale",Vector2.ONE,0.5)
		var roll := cast.create_tween()
		roll.tween_interval(0.12)
		roll.tween_property(cast,"position:y",0.0,3.4).from(110.0)


func _wrap_credit_fields(text: String) -> String:
	var split := text.rfind(" · ")
	if size.x >= 480 or split < 0:
		return text
	return text.left(split) + "\n" + text.substr(split + 3)


func credit_line(parent:Control,text:String,px:int,color:=Color.WHITE) -> Label:
	var lbl := SmaKit.wrapped(text,px,color)
	lbl.add_theme_color_override("font_shadow_color", Color("#030815"))
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(lbl)
	return lbl


func open_poster() -> void:
	if not is_instance_valid(poster):
		poster = get_parent().open_poster()
		poster.z_index = 89


func archive_and_exit() -> void:
	var result := Game.archive_career_ending(false)
	if not result.get("ok", false):
		var message := I18n.t(String(result.get("error", "legacy.errorTooEarly")))
		Game.toast_requested.emit(message)
		# Global toasts sit below the cinematic layer. Keep the action available to retry.
		if is_instance_valid(credits):
			var action := credits.find_child("ArchiveCareer", true, false) as Button
			action.text = message + "\n" + I18n.t("credits.ng")
		return
	finished.emit(Game.film_id, false)
	get_parent().return_to_title()
