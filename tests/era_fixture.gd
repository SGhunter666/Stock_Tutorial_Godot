extends RefCounted


static func visit(story: String) -> bool:
	if not Game.narrative.start_story(story): return false
	for i in 8:
		var view: Dictionary = Game.narrative.current_view()
		if view.get("cg","")!="": return true
		if view.get("type")!="line": return false
		Game.narrative.advance()
	return false


static func floor_at(banner: SmaPixelOfficeBanner, time: float, margin := false) -> void:
	var ctx: Dictionary = Game.floor_director_state()
	ctx.rivals = {"gu_yan":{"todayPct":8.4},"chen_xi":{"todayPct":2.4},"lao_chen":{"todayPct":-1.6}}
	ctx.reflecting = margin
	ctx.client = true
	ctx.index = -1.8
	ctx.chapter = 3
	banner._floor = SmaFloorDirector.direct(ctx)
	banner._walk_clock = time
	banner._layout_seats()
	banner.queue_redraw()
