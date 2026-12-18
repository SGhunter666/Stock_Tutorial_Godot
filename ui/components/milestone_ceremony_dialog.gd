class_name SmaMilestoneCeremonyDialog
extends Control

var _was_paused := false
var _closed := false


static func open_on(parent: Control, kind: String, payload: Dictionary) -> SmaMilestoneCeremonyDialog:
	var dialog := SmaMilestoneCeremonyDialog.new()
	dialog.name = "MilestoneCeremony"
	dialog._was_paused = Game.paused
	parent.add_child(dialog)
	dialog.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	Game.set_paused(true)
	dialog._build(kind, payload)
	return dialog


func _build(kind: String, data: Dictionary) -> void:
	var panel := SmaKit.modal_shell(self, dismiss, 82, 14)
	SmaKit.fit_modal(self, panel, Vector2(370,560) if size.x < 660 else Vector2(640,420))
	var body := SmaKit.vbox(8)
	panel.add_child(body)
	var gold := SmaUiTheme.speaker_color(SmaUiTheme.GOLD)
	var title := "annual" if kind == "season_award" and data.get("annual",false) else kind
	body.add_child(SmaKit.wrapped(I18n.t("ceremony."+title), 19, gold))
	var scroll := SmaKit.scroll()
	body.add_child(scroll)
	var box := SmaKit.vbox(8)
	scroll.add_child(box)
	var people := ["lin_lan","chen_xi"]
	match kind:
		"promotion":
			var rank := int(data.rank)
			var old := SmaCareer.rank_def(rank-1)
			var current := SmaCareer.rank_def(rank)
			people[1] = "gu_yan" if rank % 2 == 1 else "chen_xi"
			box.add_child(SmaKit.wrapped("%d  %s  →  %d  %s" % [rank-1, I18n.t(old.titleKey),rank,I18n.t(current.titleKey)], 15, gold))
			box.add_child(SmaKit.wrapped(I18n.t("ceremony.unlock%d" % rank if rank in [2,3,4,5] else current.descKey),13))
		"fund_launch":
			people = ["wang","lin_lan"]
			box.add_child(SmaKit.wrapped(data.name, 16, gold))
			box.add_child(SmaKit.wrapped(I18n.t("ceremony.aum", {"aum":SmaFormat.money(data.initialAum),"anchor":data.anchor}),13))
		"season_award":
			box.add_child(SmaKit.wrapped(I18n.t("ceremony.result",{"season":data.season,"rank":data.rank,"total":data.totalPeers,
				"prize":SmaFormat.money(data.walletPrize),"trust":data.trustDelta}),13))
			var badges := PackedStringArray()
			for id in data.badges:
				badges.append(I18n.t("fund.award.badge."+id))
			box.add_child(SmaKit.wrapped("   ".join(badges),13,gold))
	for who in people:
		box.add_child(SmaKit.coach_strip(who, "praise", I18n.t("ceremony."+kind+"."+who), 42))
	var seal := SmaKit.award_seal(I18n.t("ceremony.seal."+kind), SmaUiTheme.GOLD, "CeremonySeal")
	body.add_child(seal)
	var button := SmaKit.button(I18n.t("ceremony.accept"), dismiss, true)
	button.name = "CeremonyAccept"
	button.custom_minimum_size.y = 40
	body.add_child(button)
	button.focus_mode = Control.FOCUS_ALL
	button.grab_focus()
	if kind == "fund_launch": Game.sound_requested.emit("cg_bell_ring")
	SmaPixelFx.slam(seal, "S")


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and is_visible_in_tree():
		get_viewport().set_input_as_handled()
		if event.keycode in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE,KEY_ESCAPE]:
			dismiss()


func dismiss() -> void:
	if _closed: return
	_closed = true
	hide()
	Game.set_paused(_was_paused)
	queue_free()
