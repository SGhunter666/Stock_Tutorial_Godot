## Operating cash and debts are separate from all trading accounts.
class_name SmaWallet
extends RefCounted

const STARTING_CASH := 1500.0
const INTERVAL := 21
const DEBT_INTEREST := 0.01
const RENT_BY_RANK := [250.0, 400.0, 600.0, 850.0, 1200.0, 1500.0, 1850.0, 2200.0]
const LEDGER_LIMIT := 96
const AMOUNT_FIELDS := ["cash", "debt", "monthlyRent", "lifetimeEarned", "lifetimeSpent"]


static func rent_for_rank(rank: int) -> float:
	return RENT_BY_RANK[clampi(rank, 1, RENT_BY_RANK.size()) - 1]


static func create_state(rank: int = 1, day: int = 0) -> Dictionary:
	return {
		"cash": STARTING_CASH + 500.0 * (clampi(rank, 1, RENT_BY_RANK.size()) - 1),
		"debt": 0.0, "monthlyRent": rent_for_rank(rank),
		"lifetimeEarned": 0.0, "lifetimeSpent": 0.0, "ledger": [],
		"lastRentDay": maxi(0, day) - maxi(0, day) % INTERVAL,
	}


static func is_valid(saved: Dictionary, day: int) -> bool:
	if saved.is_empty():
		return true
	for key: String in AMOUNT_FIELDS:
		if not _is_amount(saved.get(key)):
			return false
	var last_rent: Variant = saved.get("lastRentDay", 0)
	if not _is_amount(last_rent) or float(last_rent) != floorf(float(last_rent)) or int(last_rent) > day:
		return false
	var ledger: Variant = saved.get("ledger")
	if not ledger is Array or ledger.size() > LEDGER_LIMIT:
		return false
	for row: Variant in ledger:
		if not row is Dictionary or not row.get("kind") is String \
				or not _is_amount(row.get("cash")) or not _is_amount(row.get("debt")):
			return false
		var entry_day: Variant = row.get("day")
		if not _is_amount(entry_day) or float(entry_day) != floorf(float(entry_day)) or int(entry_day) > day:
			return false
		var amount: Variant = row.get("amount")
		if typeof(amount) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(amount)):
			return false
	return true


static func _is_amount(amount: Variant) -> bool:
	return typeof(amount) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(amount)) and float(amount) >= 0.0


static func credit(wallet: Dictionary, amount: float, kind: String, day: int) -> void:
	if not is_finite(amount) or amount <= 0.0:
		return
	amount = SmaFormat.round_to(amount, 2)
	var debt := float(wallet["debt"])
	var repaid := minf(debt, amount)
	wallet["debt"] = SmaFormat.round_to(debt - repaid, 2)
	wallet["cash"] = SmaFormat.round_to(float(wallet["cash"]) + amount - repaid, 2)
	wallet["lifetimeEarned"] = SmaFormat.round_to(float(wallet["lifetimeEarned"]) + amount, 2)
	_record(wallet, amount, kind, day)


static func charge(wallet: Dictionary, amount: float, kind: String, day: int, allow_debt: bool = false) -> bool:
	if not is_finite(amount) or amount <= 0.0:
		return false
	amount = SmaFormat.round_to(amount, 2)
	var cash := float(wallet["cash"])
	if not allow_debt and cash < amount:
		return false
	wallet["cash"] = SmaFormat.round_to(maxf(0.0, cash - amount), 2)
	wallet["debt"] = SmaFormat.round_to(float(wallet["debt"]) + maxf(0.0, amount - cash), 2)
	wallet["lifetimeSpent"] = SmaFormat.round_to(float(wallet["lifetimeSpent"]) + amount, 2)
	_record(wallet, -amount, kind, day)
	return true


static func settle_rent(wallet: Dictionary, rank: int, day: int) -> int:
	wallet["monthlyRent"] = rent_for_rank(rank)
	var last := int(wallet.get("lastRentDay", 0))
	var months := 0
	while last + INTERVAL <= day:
		last += INTERVAL
		charge(wallet, SmaFormat.round_to(float(wallet["debt"]) * DEBT_INTEREST, 2), "interest", last, true)
		charge(wallet, float(wallet["monthlyRent"]), "rent", last, true)
		months += 1
	wallet["lastRentDay"] = last
	return months


static func _record(wallet: Dictionary, amount: float, kind: String, day: int) -> void:
	var ledger: Array = wallet["ledger"]
	ledger.push_front({"day": day, "amount": amount, "kind": kind,
		"cash": wallet["cash"], "debt": wallet["debt"]})
	if ledger.size() > LEDGER_LIMIT:
		ledger.resize(LEDGER_LIMIT)
