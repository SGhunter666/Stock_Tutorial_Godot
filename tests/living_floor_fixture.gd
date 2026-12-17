extends RefCounted

static func configure(main: SmaMain) -> void:
	Game.set_paused(true)
	Game.exchange.state.dayIndex = 24
	Game.career.quests.currentChapter = 3
	Game.narrative.seen.ch1_wang_enters = true
	Game.fund.studioTeam = [{"id":"research", "hiredDay":1}, {"id":"quant", "hiredDay":2}]
	Game.last_close_recap = {
		"closedDay":23, "nextDay":24, "date":SmaCalendar.iso_date(23),
		"pnl":1583.76, "pnlPct":1.53, "rank":2, "prevRank":3, "botCount":1, "botPnl":237.65,
		"bestExit":{"ticker":"APLA", "pnl":812.45}, "worstExit":{"ticker":"MKT", "pnl":-73.92},
	}
	Game.set_pixel_office_mode("expanded")
	main.navigate("dashboard",true)
	main._sync_compact_layout()
	main._office_banner._refresh_cast()


static func click(main: SmaMain, id: String) -> bool:
	var banner := main._office_banner
	for hit in banner._actor_hits:
		if hit.id == id:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = true
			event.position = hit.rect.get_center()
			banner._gui_input(event)
			return true
	return false


static func inspect(lab: SmaQuantScreen) -> void:
	lab.find_child("ChenXiPicks",true,false).pressed.emit()
	var picks := lab.find_child("QuantPicks",true,false)
	if picks.get_child_count():
		picks.get_child(0).pressed.emit()
	lab.find_child("QuantPreFlight",true,false).pressed.emit()
