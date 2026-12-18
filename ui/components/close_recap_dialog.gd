class_name SmaCloseRecapDialog
extends Control

var _resume := false


func setup(r: Dictionary) -> void:
	name = "CloseRecapDialog"
	_resume = not Game.paused
	if _resume:
		Game.set_paused(true)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := SmaKit.modal_shell(self, dismiss, 78, 12)
	var mobile := size.x < 690
	SmaKit.fit_modal(self, panel, Vector2(420,650) if mobile else Vector2(690,412))
	var scroll := SmaKit.scroll()
	panel.add_child(scroll)
	var body := SmaKit.vbox(8)
	scroll.add_child(body)
	var pct := float(r.get("pnlPct",0))
	var net := SmaFormat.signed_money(r.get("pnl",0))
	var grade := "big" if pct >= 2 else ("up" if pct > 0 else ("down" if pct < 0 else "flat"))
	var head := SmaKit.flow(8)
	head.add_child(SmaKit.label(I18n.t("report.title", {"day":int(r.get("closedDay",0))+1}), 17, SmaUiTheme.GOLD))
	head.add_child(SmaKit.label(I18n.t("report."+grade), 14, SmaKit.value_color(pct)))
	var letter: String = {"big":"S","up":"A","flat":"B","down":"C"}[grade]
	var seal := SmaKit.badge(" "+letter+" ",Color({"S":"#ffdb78","A":"#70e1bb","B":"#95bcff","C":"#ff967d"}[letter]),Color("#13172a"))
	seal.name = "DailySeal"
	head.add_child(seal)
	body.add_child(head)
	SmaPixelFx.slam(seal,letter)
	var metrics := GridContainer.new()
	metrics.name = "CloseMetrics"
	metrics.columns = 1 if mobile else 2
	body.add_child(metrics)
	var rank := int(r.get("rank",1))
	var delta := int(r.get("prevRank",rank)) - rank
	var bots := float(r.get("botPnl",0))
	var exits := I18n.t("report.noExit")
	if r.has("bestExit"):
		exits = "%s %s / %s %s" % [r.bestExit.ticker, SmaFormat.signed_money(r.bestExit.pnl),
			r.worstExit.ticker, SmaFormat.signed_money(r.worstExit.pnl)]
	_metric(metrics,"equity",net+" / "+SmaFormat.pct(pct))
	_metric(metrics,"rank","#%d / 4  (%+d)" % [rank,delta])
	_metric(metrics,"exits",exits)
	_metric(metrics,"bot",SmaFormat.signed_money(bots) if r.get("botCount",0)>0 or bots!=0 else I18n.t("report.noBot"))
	var actor := "lao_chen"
	var number := net
	if r.get("stopped",false) or pct < 0:
		actor = "su_he"
	elif bots > 0:
		actor = "chen_xi"
		number = SmaFormat.signed_money(bots)
	elif delta > 0:
		actor = "gu_yan"
		number = str(delta)
	elif pct >= 2:
		actor = "lin_lan"
	var comment := SmaKit.hbox(8)
	comment.name = "CloseComment"
	var comment_mood := "crisis" if (r.get("stopped", false) or pct < 0.0) else ("praise" if (pct >= 2.0 or bots > 0.0 or delta > 0) else "calm")
	comment.add_child(SmaFloorActorDialog.portrait(actor, comment_mood, 45))
	comment.add_child(SmaKit.wrapped(I18n.t("story.char."+actor+".name")+" · "+I18n.t("report."+actor, {"n":number}),13))
	body.add_child(comment)
	var hint: String = Game.next_player_guidance().title
	var actions := SmaKit.flow(6)
	if not r.get("catalysts",[]).is_empty():
		var event: Dictionary = r.catalysts[0]
		hint = I18n.t("news.template."+event.template, {"company":event.ticker, "offer":SmaFormat.money(event.get("offer",0))})
		actions.add_child(SmaKit.button(I18n.t("report.look"),func():
			get_parent().navigate("news")
			dismiss()))
	body.add_child(SmaKit.wrapped(I18n.t("report.next")+" · "+hint,12,SmaUiTheme.ACCENT))
	actions.add_child(SmaKit.button(I18n.t("report.continue"),dismiss,true))
	body.add_child(actions)
	if mobile:
		SmaKit.set_touch_targets(self,true)


func _metric(grid: GridContainer, key: String, value: String) -> void:
	var card := SmaKit.card(6)
	card.size_flags_horizontal = SIZE_EXPAND_FILL
	var box := SmaKit.vbox(3)
	card.add_child(box)
	box.add_child(SmaKit.caption(I18n.t("report."+key)))
	box.add_child(SmaKit.wrapped(value,13))
	grid.add_child(card)


func dismiss() -> void:
	hide()
	if _resume and not Game.is_story_paused() and not Game.is_cutscene_active():
		Game.set_paused(false)
	queue_free()


func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo \
			and event.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		get_viewport().set_input_as_handled()
		dismiss()
