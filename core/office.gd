## Pure logic for Kairosoft-style Pixel Trading Office renovation & furnishings.
## Career purchases use the operating wallet. Legacy RP helpers preserve the
## original calculation for migrated saves and callers.
class_name SmaOffice
extends RefCounted

const INTELLIGENCE := [
	["marketEvent", "news", "chen_xi", "!"],
	["fomcTomorrow", "news", "chen_xi", "!"],
	["fundRedemption", "fund", "su_he", "$"],
	["mandateWarning", "fund", "su_he", "$"],
	["careerRisk", "career", "su_he", "!"],
	["promotion", "career", "lin_lan", "★"],
	["fundSetup", "fund", "lin_lan", "★"],
	["rivalMargin", "dashboard", "gu_yan", "⚡"],
	["rivalLead", "dashboard", "gu_yan", "⚡"],
]


static func intelligence(context: Dictionary) -> Array[Dictionary]:
	var cards: Array[Dictionary] = []
	for spec: Array in INTELLIGENCE:
		if bool(context.get(spec[0], false)):
			cards.append({"tipKey": "desk.intel." + spec[0], "page": spec[1],
				"char": spec[2], "prefix": spec[3]})
	var kind := String(context.get("marketKind", ""))
	if kind in ["short_report", "short_squeeze", "fomc"]:
		cards.append({"tipKey": "desk.intel.%s.data" % kind, "page": "news", "char": "chen_xi", "prefix": "!"})
		cards.append({"tipKey": "desk.intel.%s.value" % kind, "page": "news", "char": "lao_chen", "prefix": "!"})
	return cards

const STARTER_RP := 160

const ITEMS := [
	{
		"id": "espresso_bar",
		"titleKey": "office.item.espresso_bar.title",
		"descKey": "office.item.espresso_bar.desc",
		"perkKey": "office.perk.espresso_bar",
		"cost": 120,
		"minRank": 1,
	},
	{
		"id": "lucky_cat",
		"titleKey": "office.item.lucky_cat.title",
		"descKey": "office.item.lucky_cat.desc",
		"perkKey": "office.perk.lucky_cat",
		"cost": 140,
		"minRank": 1,
	},
	{
		"id": "research_board",
		"titleKey": "office.item.research_board.title",
		"descKey": "office.item.research_board.desc",
		"perkKey": "office.perk.research_board",
		"cost": 180,
		"minRank": 1,
	},
	{
		"id": "bloomberg_rig",
		"titleKey": "office.item.bloomberg_rig.title",
		"descKey": "office.item.bloomberg_rig.desc",
		"perkKey": "office.perk.bloomberg_rig",
		"cost": 240,
		"minRank": 1,
	},
	{
		"id": "world_clocks",
		"titleKey": "office.item.world_clocks.title",
		"descKey": "office.item.world_clocks.desc",
		"perkKey": "office.perk.world_clocks",
		"cost": 300,
		"minRank": 2,
	},
	{
		"id": "server_rack",
		"titleKey": "office.item.server_rack.title",
		"descKey": "office.item.server_rack.desc",
		"perkKey": "office.perk.server_rack",
		"cost": 380,
		"minRank": 2,
	},
	{
		"id": "vip_lounge",
		"titleKey": "office.item.vip_lounge.title",
		"descKey": "office.item.vip_lounge.desc",
		"perkKey": "office.perk.vip_lounge",
		"cost": 460,
		"minRank": 3,
	},
	{
		"id": "bull_statue",
		"titleKey": "office.item.bull_statue.title",
		"descKey": "office.item.bull_statue.desc",
		"perkKey": "office.perk.bull_statue",
		"cost": 520,
		"minRank": 3,
	},
	{
		"id": "macro_globe",
		"titleKey": "office.item.macro_globe.title",
		"descKey": "office.item.macro_globe.desc",
		"perkKey": "office.perk.macro_globe",
		"cost": 680,
		"walletPrice": 2800.0,
		"minRank": 3,
		"prestige": true,
	},
	{
		"id": "private_vault",
		"titleKey": "office.item.private_vault.title",
		"descKey": "office.item.private_vault.desc",
		"perkKey": "office.perk.private_vault",
		"cost": 920,
		"walletPrice": 4600.0,
		"minRank": 4,
		"prestige": true,
	},
	{
		"id": "quant_cluster",
		"titleKey": "office.item.quant_cluster.title",
		"descKey": "office.item.quant_cluster.desc",
		"perkKey": "office.perk.quant_cluster",
		"cost": 1250,
		"walletPrice": 7500.0,
		"minRank": 5,
		"prestige": true,
	},
	{
		"id": "skyline_penthouse",
		"titleKey": "office.item.skyline_penthouse.title",
		"descKey": "office.item.skyline_penthouse.desc",
		"perkKey": "office.perk.skyline_penthouse",
		"cost": 1800,
		"walletPrice": 12500.0,
		"minRank": 6,
		"prestige": true,
	},
]


## Computes active non-cash gameplay perks granted by owned office furnishings.
## Never mutates trading cash so portfolio return % remains 100% pure.
static func active_perks(state: Dictionary) -> Dictionary:
	var has_espresso := is_owned(state, "espresso_bar")
	var has_cat := is_owned(state, "lucky_cat")
	var has_board := is_owned(state, "research_board")
	var has_bloomberg := is_owned(state, "bloomberg_rig")
	var has_clocks := is_owned(state, "world_clocks")
	var has_server := is_owned(state, "server_rack")
	var has_vip := is_owned(state, "vip_lounge")
	var has_bull := is_owned(state, "bull_statue")
	var has_globe := is_owned(state, "macro_globe")
	var has_vault := is_owned(state, "private_vault")
	var has_cluster := is_owned(state, "quant_cluster")
	var has_penthouse := is_owned(state, "skyline_penthouse")
	var bot_slots := 1 + (1 if has_server else 0) + (1 if has_bloomberg else 0) \
		+ (1 if has_cluster else 0)
	var xp_bonus := (10 if has_espresso else 0) + (15 if has_board else 0) \
		+ (10 if has_clocks else 0) + (15 if has_vip else 0) \
		+ (10 if has_globe else 0) + (20 if has_penthouse else 0)
	return {
		"botSlots": bot_slots,
		"xpBonusPct": xp_bonus,
		"hasDailyCoffee": has_espresso,
		"hasLuckyMood": has_cat,
		"hasJournalBoost": has_board,
		"hasDeskSentiment": has_bloomberg,
		"hasGlobalEdge": has_clocks,
		"hasVisitorBonus": has_vip,
		"hasGoldSeal": has_bull,
		"hasMacroGlobe": has_globe,
		"hasPrivateVault": has_vault,
		"hasQuantCluster": has_cluster,
		"hasPenthouse": has_penthouse,
		"researchBonusPct": (10 if has_espresso else 0) + (15 if has_globe else 0),
		"executionImprovementPct": mini(15, (10 if has_server else 0) + (5 if has_cluster else 0)),
		"redemptionGraceBonus": (1 if has_vip else 0) + (1 if has_vault else 0),
		"clientTrustBonus": (8 if has_vip else 0) + (6 if has_vault else 0),
		"privateAllocationBonusPct": (15 if has_bull else 0) + (20 if has_penthouse else 0),
	}


static func scaled_xp(state: Dictionary, base_xp: int) -> int:
	if base_xp <= 0:
		return 0
	base_xp = roundi(base_xp*state.get("xpMult",1.0))
	var bonus := int(active_perks(state).get("xpBonusPct", 0))
	return maxi(base_xp, int(round(float(base_xp) * (1.0 + float(bonus) / 100.0))))


## Pure source attribution lists so UI screens can show exactly which office
## items, prestige expansions, staff roles, or licenses produce each bonus.
static func perk_sources(state: Dictionary, has_quant_staff: bool = false,
		has_trader_staff: bool = false, has_analyst_license: bool = false) -> Dictionary:
	var bots: Array[Dictionary] = []
	if is_owned(state, "bloomberg_rig"):
		bots.append({"key": "office.item.bloomberg_rig.title", "val": "+1", "prestige": false})
	if is_owned(state, "server_rack"):
		bots.append({"key": "office.item.server_rack.title", "val": "+1", "prestige": false})
	if is_owned(state, "quant_cluster"):
		bots.append({"key": "office.item.quant_cluster.title", "val": "+1", "prestige": true})
	if has_quant_staff:
		bots.append({"key": "fund.role.quant.name", "val": "+1", "prestige": false})

	var research: Array[Dictionary] = []
	if is_owned(state, "espresso_bar"):
		research.append({"key": "office.item.espresso_bar.title", "val": "+10%", "prestige": false})
	if is_owned(state, "macro_globe"):
		research.append({"key": "office.item.macro_globe.title", "val": "+15%", "prestige": true})
	if has_analyst_license:
		research.append({"key": "license.analyst.title", "val": "+25%", "prestige": false})

	var spread: Array[Dictionary] = []
	if is_owned(state, "server_rack"):
		spread.append({"key": "office.item.server_rack.title", "val": "10%", "prestige": false})
	if is_owned(state, "quant_cluster"):
		spread.append({"key": "office.item.quant_cluster.title", "val": "5%", "prestige": true})
	if has_trader_staff:
		spread.append({"key": "fund.role.trader.name", "val": "5%", "prestige": false})

	var trust: Array[Dictionary] = []
	if is_owned(state, "vip_lounge"):
		trust.append({"key": "office.item.vip_lounge.title", "val": "+8", "prestige": false})
	if is_owned(state, "private_vault"):
		trust.append({"key": "office.item.private_vault.title", "val": "+6", "prestige": true})

	var grace: Array[Dictionary] = []
	if is_owned(state, "vip_lounge"):
		grace.append({"key": "office.item.vip_lounge.title", "val": "+1d", "prestige": false})
	if is_owned(state, "private_vault"):
		grace.append({"key": "office.item.private_vault.title", "val": "+1d", "prestige": true})

	var alloc: Array[Dictionary] = []
	if is_owned(state, "bull_statue"):
		alloc.append({"key": "office.item.bull_statue.title", "val": "+15%", "prestige": false})
	if is_owned(state, "skyline_penthouse"):
		alloc.append({"key": "office.item.skyline_penthouse.title", "val": "+20%", "prestige": true})

	return {
		"botSlots": bots,
		"researchBonusPct": research,
		"executionImprovementPct": spread,
		"clientTrustBonus": trust,
		"redemptionGraceBonus": grace,
		"privateAllocationBonusPct": alloc,
	}


static func create_state() -> Dictionary:
	return {"owned": [], "hidden": []}


static func by_id(item_id: String) -> Dictionary:
	for item in ITEMS:
		if String(item["id"]) == item_id:
			return item
	return {}


static func normalize_state(saved: Variant) -> Dictionary:
	var state := create_state()
	if typeof(saved) != TYPE_DICTIONARY:
		return state
	for key in ["owned", "hidden"]:
		var raw: Variant = saved.get(key, [])
		if typeof(raw) == TYPE_ARRAY:
			var clean: Array = []
			for entry in raw:
				var sid := String(entry)
				if not by_id(sid).is_empty() and not clean.has(sid):
					clean.append(sid)
			state[key] = clean
	if saved.has("visitors"):
		state["visitors"] = SmaVisitors.normalize_state(saved.get("visitors"))
	return state


static func total_earned_rp(academy: Dictionary, career: Dictionary, trade_count: int) -> int:
	var xp := maxi(0, int(academy.get("xp", 0)))
	var ach_count := (academy.get("achievements", []) as Array).size()
	var rank := maxi(1, int(career.get("rank", 1)))
	var cert_count := (career.get("certificates", []) as Array).size()
	var trades := clampi(trade_count, 0, 200)
	var honors := trades * 15 + (rank - 1) * 250 + cert_count * 200 + ach_count * 80
	# XP already includes its own bonus. Scale only independently earned reputation.
	var mods := SmaChallengeModifiers.combined_mutators(career.get("activeModifiers",[]))
	return STARTER_RP + xp + roundi(honors * mods.scoreMult)


static func spent_rp(state: Dictionary) -> int:
	var total := 0
	for entry in state.get("owned", []):
		var def := by_id(String(entry))
		if not def.is_empty():
			total += int(def["cost"])
	return total


static func available_rp(state: Dictionary, academy: Dictionary, career: Dictionary,
		trade_count: int) -> int:
	return maxi(0, total_earned_rp(academy, career, trade_count) - spent_rp(state))


static func is_owned(state: Dictionary, item_id: String) -> bool:
	return (state.get("owned", []) as Array).has(item_id)


static func is_displayed(state: Dictionary, item_id: String) -> bool:
	return is_owned(state, item_id) and not (state.get("hidden", []) as Array).has(item_id)


static func purchase(state: Dictionary, item_id: String, academy: Dictionary,
		career: Dictionary, trade_count: int) -> Dictionary:
	var def := by_id(item_id)
	if def.is_empty():
		return {"ok": false, "error": "office.errorUnknown"}
	if is_owned(state, item_id):
		return {"ok": false, "error": "office.errorOwned"}
	var rank := maxi(1, int(career.get("rank", 1)))
	if rank < int(def["minRank"]):
		return {"ok": false, "error": "office.errorRank"}
	var avail := available_rp(state, academy, career, trade_count)
	if avail < int(def["cost"]):
		return {"ok": false, "error": "office.errorPoints"}
	var owned: Array = state["owned"]
	owned.append(item_id)
	return {"ok": true, "item": def, "remainingRp": avail - int(def["cost"])}


static func toggle_visibility(state: Dictionary, item_id: String) -> bool:
	if not is_owned(state, item_id):
		return false
	var hidden: Array = state["hidden"]
	if hidden.has(item_id):
		hidden.erase(item_id)
		return true
	hidden.append(item_id)
	return false


static func price(item: Dictionary) -> float:
	if item.has("walletPrice"):
		return float(item["walletPrice"])
	return float(item.get("cost", 0)) * 3.0


static func purchase_with_wallet(state: Dictionary, wallet: Dictionary, item_id: String,
		rank: int, day: int) -> Dictionary:
	var def := by_id(item_id)
	if def.is_empty():
		return {"ok": false, "error": "office.errorUnknown"}
	if is_owned(state, item_id):
		return {"ok": false, "error": "office.errorOwned"}
	if rank < int(def["minRank"]):
		return {"ok": false, "error": "office.errorRank"}
	if not SmaWallet.charge(wallet, price(def), "office", day):
		return {"ok": false, "error": "wallet.officeTooExpensive"}
	state["owned"].append(item_id)
	return {"ok": true, "item": def, "remainingCash": float(wallet["cash"])}


static func execution_price(quote: Dictionary, buy: bool, improvement_pct: float) -> float:
	var raw_last: Variant = quote.get("last")
	var last := float(raw_last) if typeof(raw_last) in [TYPE_INT, TYPE_FLOAT] else 0.0
	var raw_bid: Variant = quote.get("bid")
	var bid := float(raw_bid) if typeof(raw_bid) in [TYPE_INT, TYPE_FLOAT] else last
	var raw_ask: Variant = quote.get("ask")
	var ask := float(raw_ask) if typeof(raw_ask) in [TYPE_INT, TYPE_FLOAT] else last
	var quoted := ask if buy else bid
	if ask <= bid or bid <= 0.0:
		return quoted
	return lerpf(quoted, (bid + ask) * 0.5, clampf(improvement_pct / 100.0, 0.0, 0.15))
