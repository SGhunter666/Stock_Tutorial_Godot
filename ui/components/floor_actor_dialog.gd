class_name SmaFloorActorDialog
extends Control

var actor_id: String
var host: Node
var body: VBoxContainer


func setup(id:String) -> void:
	actor_id=id
	host=get_parent()
	name="FloorActorDialog"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel:=SmaKit.modal_shell(self,dismiss,78,14)
	SmaKit.fit_modal(self,panel,Vector2(710,390) if size.x>=700 else Vector2(480,636))
	var scroll:=SmaKit.scroll()
	panel.add_child(scroll)
	body=SmaKit.vbox(12)
	scroll.add_child(body)
	_render()


static func portrait(id:String,mood:String,px:int) -> TextureRect:
	var image:=TextureRect.new()
	image.texture=load("res://assets/portraits/pixel/%s.png"%id)
	image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	image.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	image.custom_minimum_size=Vector2(px,px*4/3)
	image.size_flags_horizontal=SIZE_SHRINK_CENTER
	image.size_flags_vertical=SIZE_SHRINK_CENTER
	var overlay:=SmaPortraitAnimator.new()
	image.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	overlay.configure(id,image.texture,mood)
	return image


func _render() -> void:
	SmaKit.clear_children(body)
	var row:=Game.floor_actor_profile(actor_id)
	var hero:=actor_id=="protagonist"
	var mobile:=size.x<700
	var header:=SmaKit.hbox()
	body.add_child(header)
	var title:=Game.display_player_name()+" · "+I18n.t("floor.desk") if hero else I18n.t("story.char.%s.name"%actor_id)
	header.add_child(SmaKit.wrapped(title,19,SmaUiTheme.GOLD))
	header.add_child(SmaKit.button(I18n.t("common.close"),dismiss))
	var layout:BoxContainer=SmaKit.vbox(12) if mobile else SmaKit.hbox(20)
	body.add_child(layout)
	var left:BoxContainer=SmaKit.hbox(12) if mobile else SmaKit.vbox(10)
	if not mobile:
		left.custom_minimum_size.x=205
		left.size_flags_horizontal=SIZE_FILL
	layout.add_child(left)
	var mood:="calm"
	if row.pose in ["slump","sweat","tilt","alert"]: mood="crisis"
	elif row.pose in ["cheer","celebrate","brag"]: mood="praise"
	left.add_child(portrait(actor_id,mood,84 if mobile else 96))
	var bio:=SmaKit.vbox(6)
	left.add_child(bio)
	var right:=SmaKit.vbox(10)
	layout.add_child(right)
	var chapter:=I18n.t("cg.ch%d"%Game.career.quests.currentChapter)
	if hero:
		bio.add_child(SmaKit.wrapped(I18n.t("trait."+Game.protagonist_origin()),12,SmaUiTheme.INFO))
		bio.add_child(SmaKit.wrapped(I18n.t(SmaProtagonist.origin_def(Game.protagonist_origin()).titleKey),14,SmaUiTheme.ACCENT))
		bio.add_child(SmaKit.wrapped(I18n.t(SmaCareer.rank_def(Game.get_career_rank()).titleKey)+" · "+chapter,12))
		bio.add_child(SmaKit.wrapped(I18n.t("quests.note%d"%Game.career.protagonist.noteStage),12,SmaUiTheme.GOLD))
		var mind:=Game.mindset_summary()
		_meter(right,I18n.t(mind.meta.titleKey),int(mind.composure))
		if mind.composure<85 and mind.actions[0].ready:
			right.add_child(SmaKit.button(I18n.t("mindset.action.breath.title"),func():
				Game.apply_mindset_action("breath")
				_render()))
		var next:=Game.next_player_guidance()
		right.add_child(SmaKit.wrapped(I18n.t("floor.next"),13,SmaUiTheme.ACCENT))
		right.add_child(SmaKit.wrapped(next.title,15))
		_action(right,next.button,"NextAction",func(): host.follow_guidance(next),true)
		var shortcuts:=SmaKit.flow(6)
		right.add_child(shortcuts)
		for tab in ["quests","endings","career"]:
			_action(shortcuts,I18n.t("nav.career" if tab=="career" else "quests."+tab),tab,_jump.bind(tab))
	else:
		var bond:Dictionary=row.bond
		bio.add_child(SmaKit.wrapped(I18n.t("story.char.%s.role"%actor_id),13,SmaUiTheme.ACCENT))
		_meter(bio,"Lv.%d"%bond.rank,bond.points)
		bio.add_child(SmaKit.wrapped("Lv.3 · "+I18n.t(bond.perkKey),11,SmaUiTheme.GOLD))
		_status(right,row,chapter)
		var bubble:=SmaKit.card(9)
		right.add_child(bubble)
		bubble.add_child(SmaKit.wrapped(I18n.t(row.dialogue),14,SmaUiTheme.ACCENT))
		if row.ready:
			var read:=_action(right,I18n.t("floor.read"),"Story",func():Game.launch_bond_story(actor_id),true)
			read.add_theme_color_override("font_color",Color("#fff5b0"))
		elif row.context.cueActor==actor_id:
			_action(right,I18n.t("floor.read"),"Story",func():host.follow_guidance(Game.next_player_guidance()),true)
		var talk:=SmaKit.button(I18n.t("floor.chat") if bond.talkCooldown==0 else I18n.t("floor.skill",{"n":bond.talkCooldown}),func():
			Game.talk_to_character(actor_id)
			_render(),not row.ready)
		talk.name="BondTalk"
		talk.disabled=bond.talkCooldown>0
		right.add_child(talk)
		var dest:String={"lin_lan":"mentor","chen_xi":"quant","gu_yan":"rivals","su_he":"portfolio","zhou_heng":"macro","lao_chen":"screener","wang":"fund" if Game.is_fund_active() else "client"}[actor_id]
		_action(right,I18n.t(("floor." if dest in ["mentor","rivals","client"] else "nav.")+dest),"Signature",_jump.bind(dest))


func _status(box:VBoxContainer,row:Dictionary,chapter:String) -> void:
	var c:Dictionary=row.context
	var text: String
	var rival:Dictionary=row.stats
	if not rival.is_empty():
		text=I18n.t("floor.rank",{"rank":rival.rank,"total":SmaFormat.pct(rival.returnPct),"day":SmaFormat.pct(rival.todayPct),"dd":SmaFormat.pct_plain(rival.maxDrawdownPct,1)})
		text+=" · "+I18n.t("floor.call" if rival.marginCalled else "floor.ok")
		var holdings:=SmaKit.flow()
		box.add_child(holdings)
		for ticker in rival.holdings:
			_action(holdings,ticker,"Stock"+ticker,host.open_ticker.bind(ticker))
	elif actor_id=="wang":
		var mm:=Game.mandate_metrics()
		text=I18n.t("floor.mandate",{"capital":SmaFormat.money(mm.capital),"pct":SmaFormat.pct(mm.returnPct),"dd":SmaFormat.pct_plain(mm.drawdownPct,1),"trust":Game.mandate.get("trust",0)}) if Game.is_mandate_active() else I18n.t("floor.relationship",{"n":row.bond.points})
	elif actor_id=="su_he":
		text=I18n.t("floor.risk",{"cash":roundi(c.cash),"weight":roundi(c.weight),"dd":SmaFormat.pct_plain(c.fundDD,1)})+" · "+I18n.t("floor.call" if c.get("call",false) else "floor.ok")
	elif actor_id=="zhou_heng":
		text=I18n.t("floor.macro",{"regime":I18n.t("macro.regime."+c.macro.regime),"rate":SmaFormat.pct_plain(c.macro.policyRate,2),"days":c.nextRate})
	else:
		text=chapter+" · %d / 12"%Game.career.quests.claimedMainSteps.size()+"\n"+Game.next_player_guidance().title
	var status:=SmaKit.wrapped(text,14)
	status.name="LiveStatus"
	box.add_child(status)


func _meter(box:Container,title:String,points:int) -> void:
	box.add_child(SmaKit.label("%s  %d / 100"%[title,points],12))
	var bar:=ProgressBar.new()
	bar.show_percentage=false
	bar.custom_minimum_size.y=8
	bar.value=points
	box.add_child(bar)


func _action(parent:Container,caption:String,key:String,callback:Callable,primary:=false) -> Button:
	var b:=SmaKit.button(caption,func():
		dismiss()
		callback.call(),primary)
	b.name=key
	parent.add_child(b)
	return b


func _jump(dest:String) -> void:
	match dest:
		"quests","endings":
			host.navigate("story")
			host._screens.story.select_tab(dest)
		"mentor": host._on_office_hotspot("mentor",{"mentor":"lin_lan"})
		"rivals":
			host.navigate("dashboard")
			host._screens.dashboard.show_rival_leaderboard()
		"client": host.follow_guidance({"target":"dashboard","mandate":true})
		"fund": host.open_floor_team()
		_: host.navigate(dest)


func dismiss() -> void:
	hide()
	queue_free()


func _input(event:InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		dismiss()
