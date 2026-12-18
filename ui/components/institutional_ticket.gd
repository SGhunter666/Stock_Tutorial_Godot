class_name SmaInstitutionalTicket
extends PanelContainer

var game: Node
var book := ""
var ticker := ""
var side := "buy"
var kind := "market"
var qty := SpinBox.new()
var price := SpinBox.new()
var banner := SmaKit.wrapped("",13)
var preview := SmaKit.wrapped("",12)
var meter := ProgressBar.new()
var submit: Button
var holding_label := SmaKit.wrapped("",12)
var exits := SmaKit.hbox(4)
var orders := SmaKit.vbox(4)
var controls := {}
var last_orders := ""
var held := 0


func setup(source: Node) -> void:
	game = source
	name = "InstitutionalTicket"
	var box := SmaKit.vbox(4)
	add_child(box)
	box.add_child(banner)
	for options in [["buy","sell","short","cover"],["market","limit","stop"]]:
		var group := ButtonGroup.new()
		var row := SmaKit.flow(4)
		for key: String in options:
			var btn := SmaKit.toggle(I18n.t("trade."+key),group)
			btn.name = "Inst_"+key
			SmaKit.set_small_font(btn,12)
			btn.size_flags_horizontal = SIZE_EXPAND_FILL
			btn.pressed.connect(_choose.bind(key))
			controls[key] = btn
			row.add_child(btn)
		box.add_child(row)
	var fields := SmaKit.hbox(5)
	fields.add_child(SmaKit.label(I18n.t("desk22.qty"),12))
	for field in [qty,price]:
		field.min_value = 1 if field == qty else 0.01
		field.max_value = 10000000
		field.step = field.min_value
		field.size_flags_horizontal = SIZE_EXPAND_FILL
		field.value_changed.connect(func(_v): sync())
		fields.add_child(field)
	price.prefix = "$"
	box.add_child(fields)
	var quick := SmaKit.flow(4)
	for pct in [5,10,20,100]:
		var btn := SmaKit.button("%s%% NAV"%pct if pct<100 else I18n.t("desk22.max"),size_order.bind(pct))
		btn.name = "NAV"+str(pct)
		SmaKit.set_small_font(btn,11)
		btn.size_flags_horizontal = SIZE_EXPAND_FILL
		quick.add_child(btn)
	box.add_child(quick)
	preview.name = "InstitutionalPreview"
	box.add_child(preview)
	meter.show_percentage = false
	meter.custom_minimum_size.y = 7
	box.add_child(meter)
	submit = SmaKit.button("",_submit,true)
	submit.name = "InstitutionalSubmit"
	submit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(submit)
	box.add_child(orders)
	box.add_child(holding_label)
	for pct in [50,100]:
		var btn := SmaKit.button(I18n.t("desk22.close",{"ratio":pct}),_close.bind(pct))
		btn.size_flags_horizontal = SIZE_EXPAND_FILL
		exits.add_child(btn)
	box.add_child(exits)


func _choose(key: String) -> void:
	if key in ["buy","sell","short","cover"]:
		side = key
	else:
		kind = key
	sync()


func prefill(value: float, action: String) -> void:
	price.set_value_no_signal(value)
	if action.ends_with("_buy"): side = "buy"
	if action.ends_with("_sell"): side = "sell"
	_choose("stop" if action.begins_with("stop") else "limit")


func _params() -> Dictionary:
	return {"ticker":ticker,"side":side,"type":kind,"qty":int(qty.value),"price":price.value}


func _ledger() -> Dictionary:
	return game.mandate if book=="mandate" else game.fund


func _nav(quotes: Dictionary) -> float:
	if book == "mandate": return SmaMandate.equity(game.mandate,quotes)
	return SmaFund.equity(game.fund.account,quotes)-game.fund.get("feePayable",0)


func size_order(pct: int) -> void:
	var order := _params()
	var quotes := SmaInstitutionalOrders.preview_quotes(game.institutional_quotes(book,ticker),order)
	if not quotes.has(ticker): return
	var cap := SmaInstitutionalOrders.max_allowed(_ledger(),quotes,order,game.get_day(),book=="mandate")
	var target := floori(_nav(quotes)*pct/100.0/maxf(0.01,quotes[ticker].last))
	qty.value = cap if pct==100 else mini(cap,maxi(1,target))
	sync()


func sync() -> void:
	if game.active_trade_book == "personal": return
	var changed: bool = book!=game.active_trade_book or ticker!=game.selected_ticker
	book = game.active_trade_book
	ticker = game.selected_ticker
	var mandate := book=="mandate"
	var ledger := _ledger()
	var account: Dictionary = ledger if mandate else ledger.account
	var quotes: Dictionary = game.institutional_quotes(book,ticker)
	var accent := SmaUiTheme.GOLD if mandate else SmaUiTheme.INFO
	if changed:
		add_theme_stylebox_override("panel",SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT,accent,8,false))
		banner.add_theme_color_override("font_color",accent)
		side = "buy"
		kind = "market"
		qty.set_value_no_signal(1)
		price.set_value_no_signal(quotes.get(ticker,{}).get("last",1))
		last_orders = ""
	controls.short.visible = not mandate
	controls.cover.visible = not mandate
	for key in controls:
		controls[key].set_pressed_no_signal(key in [side,kind])
	price.visible = kind!="market"
	meter.visible = mandate
	var title := I18n.t("desk22."+book)
	var client_name := I18n.t(SmaMandate.client_def(ledger.clientId).nameKey) if mandate else str(ledger.name)
	banner.text = "%s · %s · %s" % [title,client_name,I18n.t("desk22.cash",{"cash":SmaFormat.money(account.cash,0)})]
	submit.text = "%s  /  %s %s ×%s" % [title,I18n.t("trade."+side),ticker,int(qty.value)]
	_render_orders(ledger.pendingOrders)
	submit.disabled = true
	holding_label.hide()
	exits.hide()
	if not quotes.has(ticker):
		preview.text = I18n.t("error.unknownTicker")
		return
	var last := float(quotes[ticker].last)
	var pos: Dictionary = account.positions.get(ticker,{})
	held = int(pos.get("qty",0))
	if held!=0:
		var pnl := (last-float(pos.avgCost))*held
		holding_label.text = "%s ×%d  (%s)\n"%[ticker,held,SmaFormat.pct_plain(held*last*100/maxf(1,_nav(quotes)),1)] + I18n.t("desk22.position",{
			"avg":SmaFormat.money(pos.avgCost),"mv":SmaFormat.money(held*last,0),"pnl":SmaFormat.signed_money(pnl)})
		holding_label.show()
		exits.show()
	var order := _params()
	quotes = SmaInstitutionalOrders.preview_quotes(quotes,order)
	var trial := SmaInstitutionalOrders.preview_book(ledger,mandate)
	var result := SmaInstitutionalOrders.execute(trial,quotes,order,game.get_day(),mandate)
	submit.disabled = not result.ok
	if mandate:
		var terms := SmaMandate.terms(ledger.clientId)
		var nav := maxf(1,_nav(quotes))
		var fill := SmaOffice.execution_price(quotes[ticker],side=="buy",quotes[ticker].executionImprovementPct)
		var delta := qty.value if side=="buy" else -qty.value
		var weight := (held+delta)*fill/nav
		var cash := float(trial.cash if result.ok else account.cash-delta*fill)/nav
		meter.value = weight*100/terms.position
		preview.text = I18n.t("desk22.cap",{"pos":"%.1f%%"%(weight*100),"cap":"%.0f%%"%(terms.position*100),
			"cash":"%.1f%%"%(cash*100),"floor":"%.0f%%"%(terms.cash*100)})
	else:
		var impact := SmaFund.liquidity_fill(ledger,quotes[ticker],ticker,int(qty.value),side in ["buy","cover"])
		preview.text = I18n.t("desk22.impact",{"impact":"%.3f%%"%impact.impactPct,"cost":SmaFormat.money(impact.impactCost)})
		if impact.impactCost>0: accent = SmaUiTheme.WARNING
	if not result.ok:
		preview.text += "\n"+I18n.error_text(result.error)
	preview.add_theme_color_override("font_color",accent if result.ok else SmaUiTheme.NEGATIVE)


func _render_orders(pending: Array) -> void:
	var key := book+str(pending)
	if last_orders==key: return
	last_orders = key
	SmaKit.clear_children(orders)
	if pending.is_empty(): return
	orders.add_child(SmaKit.caption(I18n.t("trade.open_orders")))
	for o in pending:
		var row := SmaKit.hbox(6)
		var info := SmaKit.wrapped("%s  %s %s ×%s @ %s"%[o.ticker,I18n.t("trade."+o.side),
			I18n.t("trade."+o.type),o.qty,SmaFormat.money(o.price)],12)
		info.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(info)
		var cancel := SmaKit.button(I18n.t("desk22.cancel"),_cancel.bind(book,str(o.id)))
		cancel.name = "CancelWorking"+str(o.id)
		row.add_child(cancel)
		orders.add_child(row)


func _cancel(target: String,id: String) -> void:
	game.cancel_institutional_order(target,id)
	sync()


func _submit() -> void:
	if book!=game.active_trade_book or ticker!=game.selected_ticker: return
	game.submit_institutional_order(book,_params())
	sync()


func _close(pct: int) -> void:
	if book!=game.active_trade_book or ticker!=game.selected_ticker: return
	game.submit_institutional_order(book,{"ticker":ticker,"type":"market","side":"sell" if held>0 else "cover",
		"qty":maxi(1,floori(absi(held)*pct/100.0))})
	sync()
