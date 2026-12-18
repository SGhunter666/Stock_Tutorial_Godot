## Modal dialogue overlay. The panel is presentation only: it renders whatever
## SmaStoryService exposes and forwards advance/choose calls.
class_name SmaDialoguePanel
extends Control

var game: Node
var _dim: ColorRect
var _panel: PanelContainer
var _mood_bar: ColorRect
var _title: Label
var _speaker: Label
var _text: Label
var _choices: VBoxContainer
var _hint: Label
var _continue: Button
var _backlog_btn: Button
var _backlog_panel: PanelContainer
var _backlog_box: VBoxContainer
var _cg := TextureRect.new()
var _effects := {}
var _elapsed := 0.0
var _portrait: TextureRect
var _portrait_anim: SmaPortraitAnimator
var _portrait_frame: PanelContainer
var _scene_story_id := ""
var _scene_log: Array[Dictionary] = []
var _last_node_id := ""
var _type_tween: Tween
var _current_char_id := ""
var _spoken_count := 0
var _spoken_character := RegEx.create_from_string(r"[\p{L}\p{N}]")
var _audio: Node
var _mobile := false
var _body: BoxContainer
var _head: BoxContainer
var _head_spacer: Control
var _footer_spacer: Control


func _enter_tree() -> void:
	_audio = get_node_or_null("/root/Sfx")


func setup(game_ref: Node) -> void:
	game = game_ref
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			_finish_typewriter())
	tree_exiting.connect(_finish_typewriter)
	_build()
	refresh()


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 50
	visible = false

	_dim = ColorRect.new()
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.02, 0.04, 0.07, 0.78)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)

	var center := SmaKit.scroll_center(self)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(900 if SmaUiTheme.is_pixel() else 820, 0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL, SmaUiTheme.ACCENT, 20, true))
	center.add_child(_panel)

	var root := SmaKit.vbox(12)
	_panel.add_child(root)
	_mood_bar = ColorRect.new()
	_mood_bar.custom_minimum_size.y = 4 if SmaUiTheme.is_pixel() else 3
	_mood_bar.color = SmaUiTheme.ACCENT_DARK
	root.add_child(_mood_bar)
	_cg.name = "ClimaxCG"
	_cg.texture_filter = TEXTURE_FILTER_NEAREST
	_cg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_cg.size_flags_horizontal = SIZE_SHRINK_CENTER
	_cg.mouse_filter = MOUSE_FILTER_IGNORE
	_cg.draw.connect(_draw_cg_frame)
	_cg.hide()
	root.add_child(_cg)
	set_process(false)
	resized.connect(_fit_cg)
	var head := BoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	_head = head
	_title = SmaKit.label("", 12, SmaUiTheme.GOLD if SmaUiTheme.is_pixel() else SmaUiTheme.DIM)
	var speaker_pill := PanelContainer.new()
	speaker_pill.add_theme_stylebox_override("panel", SmaUiTheme.readout_style(10, 4, SmaUiTheme.ACCENT))
	_speaker = SmaKit.label("", 22 if SmaUiTheme.is_pixel() else 16, SmaUiTheme.ACCENT)
	speaker_pill.add_child(_speaker)
	head.add_child(_title)
	_head_spacer = SmaKit.hspacer()
	head.add_child(_head_spacer)
	head.add_child(speaker_pill)
	_backlog_btn = SmaKit.toggle(I18n.t("story.backlog"))
	_backlog_btn.toggled.connect(func(on: bool):
		if _backlog_panel != null:
			_backlog_panel.visible = on
			if on:
				_render_backlog())
	head.add_child(_backlog_btn)
	root.add_child(head)
	root.add_child(SmaKit.separator())

	_backlog_panel = SmaKit.card(10)
	_backlog_panel.visible = false
	var backlog_scroll := SmaKit.scroll(150)
	_backlog_box = SmaKit.vbox(4)
	backlog_scroll.add_child(_backlog_box)
	_backlog_panel.add_child(backlog_scroll)
	root.add_child(_backlog_panel)

	var body := BoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	_body = body
	root.add_child(body)
	_portrait_frame = PanelContainer.new()
	var pw := 192 if SmaUiTheme.is_pixel() else 164
	var ph := 256 if SmaUiTheme.is_pixel() else 220
	_portrait_frame.custom_minimum_size = Vector2(pw + 8, ph + 8)
	_portrait_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_frame.visible = false
	if SmaUiTheme.is_pixel():
		_portrait_frame.add_theme_stylebox_override("panel",
			SmaPixelArt.card_box(Color("#08111f"), SmaUiTheme.ACCENT, Color("#040811"), 4, false))
	else:
		var portrait_style := StyleBoxFlat.new()
		portrait_style.bg_color = Color(0.04, 0.08, 0.13, 1.0)
		portrait_style.set_border_width_all(2)
		portrait_style.set_corner_radius_all(10)
		portrait_style.set_content_margin_all(2)
		_portrait_frame.add_theme_stylebox_override("panel", portrait_style)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(pw, ph)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if SmaUiTheme.is_pixel() \
		else CanvasItem.TEXTURE_FILTER_LINEAR
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_anim = SmaPortraitAnimator.new()
	_portrait_anim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_portrait.add_child(_portrait_anim)
	_portrait_frame.add_child(_portrait)
	body.add_child(_portrait_frame)
	_text = SmaKit.label("", 22 if SmaUiTheme.is_pixel() else 15)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.y = 112
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_text)

	_choices = SmaKit.vbox(8)
	root.add_child(_choices)

	var footer := SmaKit.hbox(8)
	_hint = SmaKit.caption("")
	footer.add_child(_hint)
	_footer_spacer = SmaKit.hspacer()
	footer.add_child(_footer_spacer)
	_continue = SmaKit.button(I18n.t("story.continue"), _advance, true)
	_continue.custom_minimum_size.x = 140
	footer.add_child(_continue)
	root.add_child(footer)


func set_mobile_layout(enabled: bool, viewport_width: float) -> void:
	_panel.custom_minimum_size.x = clampf(viewport_width - 40.0, 215.0, 560.0) \
		if enabled else (900 if SmaUiTheme.is_pixel() else 820)
	_fit_cg()
	if _mobile == enabled:
		return
	_mobile = enabled
	_head.vertical = enabled
	_body.vertical = enabled
	_head_spacer.visible = not enabled
	_footer_spacer.visible = not enabled
	_hint.visible = not enabled
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if enabled else TextServer.AUTOWRAP_OFF
	_speaker.autowrap_mode = _title.autowrap_mode
	SmaKit.set_small_font(_speaker, 16 if enabled else 22)
	var dimensions := Vector2(72, 96) if enabled else (Vector2(192, 256) if SmaUiTheme.is_pixel() else Vector2(164, 220))
	_portrait.custom_minimum_size = dimensions
	_portrait_frame.custom_minimum_size = dimensions + Vector2(8, 8)
	_portrait_frame.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if enabled else Control.SIZE_FILL
	SmaKit.set_small_font(_text, 14 if enabled else (22 if SmaUiTheme.is_pixel() else 15))
	_apply_mobile_choices()


func _apply_mobile_choices() -> void:
	SmaKit.set_touch_targets(self, _mobile)
	for choice: Button in _choices.get_children():
		choice.clip_text = _mobile
		choice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if _mobile else TextServer.AUTOWRAP_OFF
		if _mobile:
			SmaKit.set_small_font(choice, 11)
			choice.tooltip_text = choice.text


func _apply_mood(story_id: String) -> void:
	var dim_color := Color(0.02, 0.04, 0.07, 0.78)
	var bar_color := SmaUiTheme.ACCENT_DARK
	if story_id in ["black_friday", "crisis_eve", "leverage_night", "macro_shock"]:
		dim_color = Color(0.11, 0.03, 0.04, 0.84)
		bar_color = SmaUiTheme.NEGATIVE
	elif story_id in ["opening", "graduation", "graduation_unfunded", "epilogue"]:
		dim_color = Color(0.04, 0.06, 0.11, 0.82)
		bar_color = SmaUiTheme.ACCENT
	elif story_id in ["research", "options_expiry", "short_mirror"]:
		dim_color = Color(0.03, 0.05, 0.11, 0.82)
		bar_color = SmaUiTheme.INFO
	if _dim != null:
		_dim.color = dim_color
	if _mood_bar != null:
		_mood_bar.color = bar_color


func _render_backlog() -> void:
	if _backlog_box == null:
		return
	SmaKit.clear_children(_backlog_box)
	if _scene_log.is_empty():
		_backlog_box.add_child(SmaKit.muted(I18n.t("story.backlogEmpty"), 11))
		return
	for entry in _scene_log:
		var line := SmaKit.label("%s: %s" % [
			String(entry.get("speaker", "")), String(entry.get("text", ""))],
			11, SmaUiTheme.MUTED)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_backlog_box.add_child(line)


func refresh() -> void:
	if game == null or not game.started or game.narrative == null:
		visible = false
		return
	if game.is_cutscene_active() or not game.narrative.is_active():
		visible = false
		_cg.hide()
		set_process(false)
		_scene_story_id = ""
		_last_node_id = ""
		_scene_log.clear()
		if _backlog_panel != null:
			_backlog_panel.visible = false
		if _backlog_btn != null:
			_backlog_btn.set_pressed_no_signal(false)
		return
	var view: Dictionary = game.narrative.current_view()
	visible = true
	var story_id := String(view.get("story_id", ""))
	var node_id := String(view.get("node_id", ""))
	if story_id != _scene_story_id:
		_scene_story_id = story_id
		_last_node_id = ""
		_scene_log.clear()
		if _backlog_panel != null:
			_backlog_panel.visible = false
		if _backlog_btn != null:
			_backlog_btn.set_pressed_no_signal(false)
	_apply_mood(story_id)
	var title_text := String(view.get("title", ""))
	if bool(view.get("replay", false)):
		title_text = "%s · %s" % [title_text, I18n.t("story.replayBadge")]
	_title.text = title_text
	var speaker_text := String(view.get("speaker", ""))
	var body_text := String(view.get("text", ""))
	_speaker.text = speaker_text
	var changed := _text.text != body_text
	_text.text = body_text
	_current_char_id = String(view.get("character", ""))
	if node_id != "" and node_id != _last_node_id:
		_last_node_id = node_id
		_scene_log.append({"speaker": speaker_text, "text": body_text})
		if _scene_log.size() > 24:
			_scene_log = _scene_log.slice(_scene_log.size() - 24)
		if _backlog_panel != null and _backlog_panel.visible:
			_render_backlog()
		_start_typewriter(body_text)
	elif changed or bool(game.settings.get("reducedMotion", false)):
		_finish_typewriter()
	var accent := SmaUiTheme.ACCENT
	var color_text := String(view.get("portraitColor", ""))
	if color_text != "" and Color.html_is_valid(color_text):
		accent = Color.html(color_text)
	var ink := SmaUiTheme.speaker_color(accent)
	_speaker.add_theme_color_override("font_color", ink)
	_speaker.get_parent().add_theme_stylebox_override("panel", SmaUiTheme.readout_style(10, 4, ink))
	var portrait_path := String(view.get("portrait", ""))
	var char_id := _current_char_id
	if portrait_path != "" and SmaUiTheme.is_pixel():
		var px_path := "res://assets/portraits/pixel/%s.png" % char_id
		if char_id != "" and ResourceLoader.exists(px_path):
			portrait_path = px_path
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if SmaUiTheme.is_pixel() \
		else CanvasItem.TEXTURE_FILTER_LINEAR
	if portrait_path != "" and ResourceLoader.exists(portrait_path):
		var texture := load(portrait_path) as Texture2D
		if texture != null:
			_portrait.texture = texture
			_portrait_frame.visible = true
			if _portrait_anim != null:
				_portrait_anim.configure(char_id, texture,
					SmaPortraitAnimator.resolve_mood(story_id, body_text))
				_portrait_anim.set_talking(_is_typing())
			if SmaUiTheme.is_pixel():
				_portrait_frame.add_theme_stylebox_override("panel",
					SmaPixelArt.card_box(Color("#08111f"), accent, Color("#040811"), 4, false))
			else:
				var portrait_style := _portrait_frame.get_theme_stylebox("panel") as StyleBoxFlat
				if portrait_style != null:
					portrait_style.border_color = accent
		else:
			_portrait_frame.visible = false
	else:
		_portrait_frame.visible = false
	_show_plate(view)
	SmaKit.clear_children(_choices)
	var node_type := String(view.get("type", "line"))
	var has_choices := node_type == "choice"
	_choices.visible = has_choices
	_continue.visible = not has_choices
	if has_choices:
		var visible_choices: Array = view.get("choices", [])
		for pos in visible_choices.size():
			var choice: Dictionary = visible_choices[pos]
			var label_text := "%d. %s" % [pos + 1, String(choice["text"])]
			var button := SmaKit.button(label_text, _choose.bind(int(choice["index"])))
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.focus_mode = Control.FOCUS_ALL
			if SmaUiTheme.mode == "light":
				button.add_theme_color_override("font_focus_color", SmaUiTheme.TEXT)
			button.custom_minimum_size.y = 38
			button.set_meta("choice_index", int(choice["index"]))
			_choices.add_child(button)
		if _choices.get_child_count() == 0:
			_choices.visible = false
			_continue.visible = true
		else:
			var first_choice: Button = _choices.get_child(0)
			_focus_choice.call_deferred(first_choice)
	_hint.text = I18n.t("story.choiceKeys") if _choices.visible else I18n.t("story.advanceKeys")
	_apply_mobile_choices()


func _start_typewriter(body_text: String) -> void:
	_finish_typewriter()
	if DisplayServer.get_name() == "headless" \
			or bool(game.settings.get("reducedMotion", false)) \
			or body_text.length() < 8:
		_text.visible_characters = -1
		if _portrait_anim != null:
			_portrait_anim.set_talking(false)
		return
	_text.visible_characters = 0
	if _portrait_anim != null:
		_portrait_anim.set_talking(true)
	var duration := clampf(float(body_text.length()) * 0.012, 0.25, 1.35)
	_type_tween = create_tween()
	_type_tween.tween_method(_update_typewriter, 0, body_text.length(), duration)
	_type_tween.tween_callback(func():
		_text.visible_characters = -1
		if _portrait_anim != null:
			_portrait_anim.set_talking(false))


func _update_typewriter(count: int) -> void:
	if not is_visible_in_tree() or bool(game.settings.get("reducedMotion", false)):
		_finish_typewriter()
		return
	var previous := _text.visible_characters
	_text.visible_characters = count
	if not SmaUiTheme.is_pixel() or previous < 0 or count <= previous:
		return
	# A single rendered frame can reveal several letters. Count Unicode letters
	# and numbers only, including Han characters, without replaying missed audio.
	var before := _spoken_count
	_spoken_count += _spoken_character.search_all(_text.text, previous, count).size()
	if (_spoken_count >> 1) > (before >> 1) and is_instance_valid(_audio):
		_audio.play_talk_blip(_current_char_id)


func _finish_typewriter() -> void:
	if is_instance_valid(_audio):
		_audio.stop_talk_blip()
	_spoken_count = 0
	if _type_tween != null and _type_tween.is_valid():
		_type_tween.kill()
	_type_tween = null
	if _text != null:
		_text.visible_characters = -1
	if _portrait_anim != null:
		_portrait_anim.set_talking(false)


func _is_typing() -> bool:
	return _type_tween != null and _type_tween.is_valid() and _type_tween.is_running()


func _focus_choice(button: Variant) -> void:
	if button != null and is_instance_valid(button):
		var b := button as Button
		if b != null and b.is_inside_tree() and b.is_visible_in_tree():
			b.grab_focus()


func _advance() -> void:
	if _is_typing():
		_finish_typewriter()
		return
	if game == null or game.narrative == null:
		return
	game.narrative.advance()
	refresh()


func _choose(index: int) -> void:
	_finish_typewriter()
	if game == null or game.narrative == null:
		return
	game.narrative.choose(index)
	refresh()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if _choices.visible:
			var number_keys := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9]
			var idx := number_keys.find(event.keycode)
			if idx >= 0 and idx < _choices.get_child_count():
				var btn := _choices.get_child(idx) as Button
				if btn != null and btn.has_meta("choice_index"):
					_choose(int(btn.get_meta("choice_index")))
					get_viewport().set_input_as_handled()
					return
		if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER or event.keycode == KEY_SPACE:
			if _continue.visible:
				_advance()
				get_viewport().set_input_as_handled()


func _fit_cg() -> void:
	var width := _panel.custom_minimum_size.x-52
	var units := clampi(int(minf(width/16.0,(size.y-320)/9.0)), 9, 48)
	if size.y<=760: units = mini(units,36)
	_cg.custom_minimum_size = Vector2(16,9)*units


func _show_plate(view: Dictionary) -> void:
	var path: String = view.cg
	if path.is_empty() or not ResourceLoader.exists(path):
		_cg.hide()
		set_process(false)
		return
	var reveal := not _cg.visible or _cg.texture == null or _cg.texture.resource_path!=path
	_portrait_frame.hide()
	_cg.texture = load(path)
	_cg.show()
	_fit_cg()
	_effects = view.cgEffects
	var animate: bool = not game.settings.get("reducedMotion",false) and DisplayServer.get_name()!="headless"
	set_process(animate)
	if not animate: _cg.modulate.a = 1.0
	if reveal and animate:
		_elapsed = 0.0
		_cg.modulate.a = 0.0
		if is_instance_valid(_audio): _audio.play("cg_reveal")


func _process(delta: float) -> void:
	_elapsed += delta
	_cg.modulate.a = minf(1.0,_elapsed*4.0)
	_cg.queue_redraw()


func _draw_cg_frame() -> void:
	_cg.draw_rect(Rect2(Vector2.ZERO,_cg.size).grow(2),SmaUiTheme.GOLD,false,2)
	if not is_processing(): return
	var scale_px := _cg.size.x/320.0
	for i in 10:
		var t := fmod(_elapsed*0.55+i*0.37,1.0)
		var p := Vector2(10+i*31,80-t*69)
		var color := Color(1,0.88,0.54,0.42*sin(t*PI))
		var dims := Vector2.ONE
		if _effects.has("dust"):
			p = Vector2(22+i*28+sin(t*4+i)*4, 139-t*122)
			color = Color(1,0.82,0.41,0.62*sin(t*PI))
		elif _effects.has("rain"):
			p = Vector2(6+i*7,t*72)
			dims.y = 4
			color = Color(0.7,0.86,1,0.42)
		elif _effects.has("steam"):
			var cup := 247 if _current_char_id=="lao_chen" else 193
			p = Vector2(cup+sin(t*7+i%2)*3,151-t*24)
			if _cg.texture.resource_path.ends_with("main_wang_mandate.png"):
				p += Vector2(88,-34)
			color = Color(1,1,0.95,0.48*(1-t))
		elif _effects.has("serverLeds"):
			p = Vector2(150+i%2*6,12+i*5)
			color = Color(0.45,1,0.87,0.75 if t<0.25 else 0.0)
		_cg.draw_rect(Rect2((p*scale_px).round(),(dims*scale_px).ceil()),color)
