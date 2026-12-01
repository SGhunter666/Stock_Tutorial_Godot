## First-trade plans, receipts, risk tracking and closing review.
class_name SmaIntroController
extends RefCounted


static func has_task(host: Node) -> bool:
	return not host.intro.is_empty() and not bool(host.intro.get("complete", false))


static func set_plan(host: Node, reason: String, exit_rule: String, max_loss: float) -> bool:
	if not has_task(host) or not host.intro["review"].is_empty():
		return false
	var existing: Dictionary = host.intro["plan"]
	if not host.intro["receipt"].is_empty() and bool(existing.get("beforeFill", false)):
		return false
	reason = reason.strip_edges().left(180)
	exit_rule = exit_rule.strip_edges().left(180)
	if reason.is_empty() or exit_rule.is_empty() or not is_finite(max_loss) or max_loss <= 0.0:
		return false
	host.intro["plan"] = {"reason": reason, "exitRule": exit_rule, "maxLoss": max_loss,
		"beforeFill": host.intro["receipt"].is_empty()}
	host.save_game(false)
	host.state_changed.emit("intro")
	return true


static func finish_review(host: Node) -> void:
	if not has_task(host) or host.intro["review"].is_empty():
		return
	host.intro["complete"] = true
	host.save_game(false)
	host.state_changed.emit("intro")


static func set_exit_outcome(host: Node, value: String) -> void:
	if not has_task(host) or host.intro["review"].is_empty() or host.intro["plan"].is_empty():
		return
	if value not in ["unrecorded", "triggered", "notTriggered"]:
		return
	host.intro["review"]["exitOutcome"] = value
	host.save_game(false)
	host.state_changed.emit("intro")


static func record_fill(host: Node, fill: Dictionary) -> void:
	if not has_task(host) or not host.intro["review"].is_empty():
		return
	var order_id := String(fill.get("orderId", ""))
	var receipt: Dictionary = host.intro["receipt"]
	if not receipt.is_empty() and receipt.get("orderId") != order_id:
		_reduce_open_position(host, receipt, fill)
		return
	var qty := int(fill["qty"])
	var price := float(fill["price"])
	var ticker := String(fill["ticker"])
	var position_key := "shorts" if fill.get("action") in ["openShort", "closeShort"] else "positions"
	var equity: float = host.get_equity()
	var held := int(host.exchange.state["account"][position_key].get(ticker, {}).get("qty", 0))
	var total_qty := int(receipt.get("qty", 0)) + qty
	var total_value := float(receipt.get("gross", 0.0)) + qty * price
	if receipt.is_empty() and fill["action"] in ["openLong", "openShort"]:
		host.intro["risk"] = {"openQty": 0, "openBasis": 0.0, "maxLoss": 0.0}
	if host.intro.has("risk"):
		var risk: Dictionary = host.intro["risk"]
		risk["openQty"] = int(risk["openQty"]) + qty
		risk["openBasis"] = float(risk["openBasis"]) + qty * price
	host.intro["receipt"] = {"orderId": order_id, "ticker": ticker, "side": fill["side"],
		"day": int(receipt.get("day", fill["day"])), "qty": total_qty, "gross": total_value,
		"price": total_value / total_qty, "fee": float(receipt.get("fee", 0.0)) + float(fill["fee"]),
		"weight": held * price / equity * 100.0 if equity > 0.0 else 0.0}


static func _reduce_open_position(host: Node, receipt: Dictionary, fill: Dictionary) -> void:
	if not host.intro.has("risk") or fill["ticker"] != receipt["ticker"]:
		return
	var close_action := "closeShort" if receipt["side"] == "short" else "closeLong"
	if fill["action"] != close_action:
		return
	var risk: Dictionary = host.intro["risk"]
	var held := int(risk["openQty"])
	if held <= 0:
		return
	sample_open_loss(host)
	var remaining := maxi(0, held - int(fill["qty"]))
	risk["openBasis"] = float(risk["openBasis"]) * remaining / held
	risk["openQty"] = remaining


static func sample_open_loss(host: Node) -> void:
	if not host.intro.has("risk") or not host.intro["review"].is_empty():
		return
	var risk: Dictionary = host.intro["risk"]
	var qty := int(risk["openQty"])
	if qty <= 0:
		return
	var receipt: Dictionary = host.intro["receipt"]
	var company: Dictionary = host.exchange.state["companies"].get(receipt["ticker"], {})
	if company.is_empty():
		return
	var pnl := qty * float(company["last"]) - float(risk["openBasis"])
	var loss := pnl if receipt["side"] == "short" else -pnl
	risk["maxLoss"] = maxf(float(risk["maxLoss"]), loss)


static func record_close(host: Node) -> void:
	if not has_task(host) or host.intro["receipt"].is_empty() or not host.intro["review"].is_empty():
		return
	sample_open_loss(host)
	var equity: float = host.get_equity()
	var cash_pct: float = host.get_cash() / equity * 100.0 if equity > 0.0 else 0.0
	var session_fees := 0.0
	for trade: Dictionary in host.exchange.state["account"]["trades"]:
		if int(trade.get("day", -1)) == host.get_day():
			session_fees += float(trade.get("fee", 0.0))
	host.intro["review"] = {"day": host.get_day(), "equity": equity, "cashPct": cash_pct,
		"fees": session_fees, "cashTargetMet": cash_pct >= host.INTRO_CASH_TARGET}
	var first_trade_pnl: Variant = _first_trade_pnl_at_close(host)
	if first_trade_pnl != null:
		host.intro["review"]["firstTradePnl"] = first_trade_pnl
	if host.intro.has("risk"):
		host.intro["review"]["maxOpenLoss"] = SmaFormat.round_to(float(host.intro["risk"]["maxLoss"]), 2)


static func _first_trade_pnl_at_close(host: Node) -> Variant:
	var receipt: Dictionary = host.intro["receipt"]
	if receipt["side"] not in ["buy", "short"]:
		return null
	var ticker := String(receipt["ticker"])
	var is_short: bool = receipt["side"] == "short"
	var close_action := "closeShort" if is_short else "closeLong"
	var direction := -1.0 if is_short else 1.0
	var opened := 0
	var open_qty := 0
	var open_cost := 0.0
	var pnl := 0.0
	for trade: Dictionary in host.exchange.state["account"]["trades"]:
		if trade.get("ticker") != ticker or int(trade.get("day", -1)) != host.get_day():
			continue
		var qty := int(trade["qty"])
		var price := float(trade["price"])
		var fee := float(trade.get("fee", 0.0))
		if trade.get("orderId") == receipt["orderId"]:
			opened += qty
			open_qty += qty
			open_cost += qty * price
			pnl -= fee
		elif trade.get("action") == close_action and open_qty > 0:
			var closed := mini(open_qty, qty)
			var basis := open_cost / open_qty * closed
			pnl += (closed * price - basis) * direction - fee * closed / qty
			open_qty -= closed
			open_cost -= basis
	if opened != int(receipt["qty"]):
		return null
	var mark := float(host.exchange.state["companies"][ticker]["last"])
	return SmaFormat.round_to(pnl + (open_qty * mark - open_cost) * direction, 2)
