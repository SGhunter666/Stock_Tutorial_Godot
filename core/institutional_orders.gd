## Working orders share the same accounting path as immediate execution.
## No cash or shares are reserved. Earlier fills can invalidate later orders.
class_name SmaInstitutionalOrders
extends RefCounted


static func _valid(order: Dictionary, mandate: bool) -> bool:
	var side: Variant = order.get("side")
	if side not in (["buy","sell"] if mandate else ["buy","sell","short","cover"]):
		return false
	if order.get("type") not in ["limit","stop"] or not order.get("ticker") is String:
		return false
	for key in ["qty","price"]:
		var value: Variant = order.get(key)
		if typeof(value) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(value) or value <= 0:
			return false
	return not order.ticker.is_empty() and order.qty == floorf(order.qty) and order.qty <= 1000000000


static func restore(book: Dictionary, raw: Dictionary, mandate: bool) -> void:
	book.pendingOrders = []
	book.nextOrderId = 1
	if typeof(raw.get("nextOrderId")) in [TYPE_INT,TYPE_FLOAT]:
		book.nextOrderId = maxi(1,int(raw.nextOrderId))
	if book.status != "active" or not raw.get("pendingOrders") is Array:
		return
	var seen := {}
	for order in raw.pendingOrders:
		if not order is Dictionary or not _valid(order,mandate):
			continue
		var id := str(order.get("id",""))
		if not id.is_valid_int() or int(id)<=0 or seen.has(id):
			continue
		seen[id] = true
		book.nextOrderId = maxi(book.nextOrderId,int(id)+1)
		book.pendingOrders.append({"id":id,"type":order.type,"side":order.side,"ticker":order.ticker,
			"qty":int(order.qty),"price":float(order.price),"day":int(str(order.get("day",0)))})


static func execute(book: Dictionary, quotes: Dictionary, order: Dictionary, day: int, mandate: bool) -> Dictionary:
	var tk: String = order.ticker
	var qty := int(order.qty)
	var quote: Dictionary = quotes.get(tk,{})
	if quote.is_empty() or quote.get("delisted",false):
		return {"ok":false,"error":"error.unknownTicker"}
	if mandate and order.side not in ["buy","sell"]:
		return {"ok":false,"error":"desk22.invalid"}
	if mandate:
		var improvement := float(quote.get("executionImprovementPct",0))
		var discount := float(quote.get("feeDiscount",0))
		if order.side == "buy":
			if quote.get("locked",false):
				return {"ok":false,"error":"mandate.errorLockedTicker"}
			return SmaMandate.buy(book,quotes,tk,qty,day,improvement,quote.get("company",{}),discount)
		return SmaMandate.sell(book,quotes,tk,qty,day,improvement,discount)
	if book.get("status") != "active":
		return {"ok":false,"error":"fund.errorNotActive"}
	var held := int(book.account.positions.get(tk,{}).get("qty",0))
	if (order.side == "sell" and held < qty) or (order.side == "cover" and -held < qty):
		return {"ok":false,"error":"desk22.shares"}
	match order.side:
		"buy": return SmaFund.buy(book,quotes,tk,qty,day)
		"sell": return SmaFund.sell(book,quotes,tk,qty,day)
		"short": return SmaFund.short_sell(book,quotes,tk,qty,day)
		"cover": return SmaFund.cover(book,quotes,tk,qty,day)
	return {"ok":false,"error":"desk22.invalid"}


static func submit(book: Dictionary, quotes: Dictionary, params: Dictionary, day: int, mandate: bool) -> Dictionary:
	var order := {"ticker":str(params.get("ticker","")).to_upper(),"type":params.get("type"),
		"side":params.get("side"),"qty":params.get("qty"),"day":day,
		"price":params.get("price",params.get("limitPrice" if params.get("type")=="limit" else "stopPrice"))}
	if not _valid(order,mandate):
		return {"ok":false,"error":"desk22.invalid"}
	var proposed := preview_quotes(quotes,order)
	var check := execute(preview_book(book,mandate),proposed,order,day,mandate)
	if not check.ok:
		return check
	order.id = str(book.get("nextOrderId",1))
	book.nextOrderId = int(order.id)+1
	book.pendingOrders.append(order)
	return {"ok":true,"order":order.duplicate(),"id":order.id}


static func cancel(book: Dictionary, id: Variant) -> bool:
	for order in book.get("pendingOrders",[]):
		if str(id)==str(order.id):
			book.pendingOrders.erase(order)
			return true
	return false


static func crossed(order: Dictionary, quote: Dictionary) -> bool:
	var buy: bool = order.side in ["buy","cover"]
	if order.type == "stop":
		return quote.last >= order.price if buy else quote.last <= order.price
	var price := SmaOffice.execution_price(quote,buy,0.0)
	return price <= order.price if buy else price >= order.price


static func process(book: Dictionary, quotes: Dictionary, day: int, mandate: bool) -> Array:
	var events := []
	for order in book.get("pendingOrders",[]).duplicate():
		var quote: Dictionary = quotes.get(order.ticker,{})
		if book.status == "active" and not quote.is_empty() and not quote.get("delisted",false):
			if quote.get("halted",false) or not crossed(order,quote):
				continue
		# Stage a fill so market impact can never take a limit through its price.
		var staged := book.duplicate(true)
		var result := execute(staged,quotes,order,day,mandate)
		if result.ok:
			var trade: Dictionary = result.trade if mandate else staged.account.trades.back()
			if order.type == "limit":
				var buy: bool = order.side in ["buy","cover"]
				if (buy and trade.price > order.price) or (not buy and trade.price < order.price):
					continue
			trade.orderId = order.id
			trade.stopTriggered = order.type == "stop"
			trade.realized = result.get("realized",trade.get("realized",0.0))
			if mandate:
				for key in ["positions","cash","trades","feesPaid","realizedPnl"]:
					book[key] = staged[key]
			else:
				book.account = staged.account
			result.trade = trade
		cancel(book,order.id)
		result.order = order
		events.append(result)
	return events


static func preview_quotes(quotes: Dictionary, order: Dictionary) -> Dictionary:
	if order.type == "market" or not quotes.has(order.ticker):
		return quotes
	var proposed := quotes.duplicate()
	var q: Dictionary = quotes[order.ticker].duplicate()
	for field in ["last","ask","bid"]:
		q[field] = order.price
	proposed[order.ticker] = q
	return proposed


# Size from the same checks as fills, including spread, levy and market impact.
static func max_allowed(book: Dictionary, quotes: Dictionary, order: Dictionary, day: int, mandate: bool) -> int:
	var tk: String = order.ticker
	if not quotes.has(tk): return 0
	var account: Dictionary = book if mandate else book.account
	var nav := SmaMandate.equity(book,quotes) if mandate else SmaFund.equity(account,quotes)
	var high := ceili(2.0 * nav / maxf(0.01,quotes[tk].last))
	if order.side in ["sell","cover"]:
		high = absi(int(account.positions.get(tk,{}).get("qty",0)))
	elif mandate:
		high = SmaMandate.max_buyable_qty(book,quotes,tk)
	var low := 0
	var trial := order.duplicate()
	while low < high:
		var mid := ceili((low+high)*0.5)
		trial.qty = mid
		if execute(preview_book(book,mandate),quotes,trial,day,mandate).ok:
			low = mid
		else:
			high = mid-1
	return low


## Only the trading ledger is mutable during execution. Keep previews independent
## of historical reports, client data, staff and the size of the save file.
static func preview_book(book: Dictionary, mandate: bool) -> Dictionary:
	var draft := book.duplicate()
	if not mandate and book.get("account") is Dictionary:
		draft.account = book.account.duplicate()
	var account: Dictionary = draft if mandate else draft.get("account",{})
	account.positions = account.get("positions",{}).duplicate(true)
	account.trades = []
	return draft
