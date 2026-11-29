extends Node

func _ready() -> void:
	Game.save_path = OS.get_cmdline_user_args()[0]
	Game.new_game("beta-24-acceptance")
	Game.set_paused(true)
	for line in 30:
		if not Game.narrative.is_active():
			break
		if Game.narrative.current_view().get("type") == "choice":
			Game.narrative.choose(0)
		else:
			Game.narrative.advance()
	Game.set_paused(true)
	var first := Game.exchange.submit_order({"ticker": "APLA", "side": "buy",
		"type": "market", "qty": 5})
	var pending := Game.exchange.submit_order({"ticker": "APLA", "side": "buy",
		"type": "limit", "limitPrice": 10.0, "qty": 12})
	if ProjectSettings.get_setting("application/config/version") != "beta-23" \
			or not first.get("ok") or not pending.get("ok") \
			or Game.get_position_qty("APLA") != 5 or pending["order"]["remaining"] != 12 \
			or not Game.save_game(false):
		push_error("Beta-23 fixture generation failed")
		get_tree().quit(1)
		return
	print("LEGACY beta-23 confirmed, 5 APLA shares, 12 pending, id=", pending["order"]["id"])
	get_tree().quit()
