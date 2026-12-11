## Pure logic for Trading Floor Random Visitors & Interactive Desk Cat ("橘宝").
## Spawns deterministic 2-choice pixel floor guests (financial reporter, retired
## legendary PM, stealth allocator, visiting quant, exchange inspector, guest
## barista) and tracks daily petting / tuna treats for the office tabby cat.
## Zero UI dependencies; optional office["visitors"] under SAVE_VERSION = 1.
class_name SmaVisitors
extends RefCounted

const FIRST_SPAWN_DAY := 1
const MIN_COOLDOWN_DAYS := 3
const MAX_COOLDOWN_DAYS := 5
const STAY_DAYS := 1 # Expires after spawnDay + 1 (2 sessions to greet)
const MAX_HISTORY := 20
const TREAT_COST := 30.0

const VISITORS := [
	{
		"id": "reporter",
		"colorHex": "#38bdf8",
		"hairHex": "#1e293b",
		"female": true,
		"choices": [
			{"id": "interview", "walletCost": 0.0},
			{"id": "off_record", "walletCost": 0.0},
		],
	},
	{
		"id": "legend_pm",
		"colorHex": "#fbbf24",
		"hairHex": "#cbd5e1",
		"female": false,
		"choices": [
			{"id": "risk_tea", "walletCost": 0.0},
			{"id": "alpha_tip", "walletCost": 0.0},
		],
	},
	{
		"id": "allocator",
		"colorHex": "#a855f7",
		"hairHex": "#0f172a",
		"female": false,
		"choices": [
			{"id": "pitch_discipline", "walletCost": 0.0},
			{"id": "pitch_bold", "walletCost": 0.0},
		],
	},
	{
		"id": "quant_geek",
		"colorHex": "#22c55e",
		"hairHex": "#334155",
		"female": false,
		"choices": [
			{"id": "swap_notes", "walletCost": 0.0},
			{"id": "latency_tune", "walletCost": 100.0},
		],
	},
	{
		"id": "inspector",
		"colorHex": "#14b8a6",
		"hairHex": "#1e293b",
		"female": true,
		"choices": [
			{"id": "open_books", "walletCost": 0.0},
			{"id": "brief_chat", "walletCost": 0.0},
		],
	},
	{
		"id": "barista",
		"colorHex": "#fb923c",
		"hairHex": "#78350f",
		"female": true,
		"choices": [
			{"id": "treat_floor", "walletCost": 80.0},
			{"id": "solo_cup", "walletCost": 0.0},
		],
	},
]


static func create_state() -> Dictionary:
	return {
		"active": {},
		"lastSpawnDay": -999,
		"spawnCount": 0,
		"resolvedCount": 0,
		"petMood": 64,
		"petCount": 0,
		"treatCount": 0,
		"lastPetDay": -999,
		"lastTreatDay": -999,
		"history": [],
	}


static func ensure_state(office: Dictionary) -> Dictionary:
	if not office.has("visitors") or typeof(office.get("visitors")) != TYPE_DICTIONARY:
		office["visitors"] = create_state()
	return office["visitors"]


static func by_id(visitor_id: String) -> Dictionary:
	for v in VISITORS:
		if String(v["id"]) == visitor_id:
			return v
	return {}


static func _valid_num(v: Variant) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v))


static func is_valid(raw: Variant) -> bool:
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = raw
	for k in ["spawnCount", "resolvedCount", "petCount", "treatCount"]:
		if d.has(k) and (not _valid_num(d[k]) or int(d[k]) < 0):
			return false
	if d.has("petMood") and (not _valid_num(d["petMood"]) or int(d["petMood"]) < 0 or int(d["petMood"]) > 100):
		return false
	for dk in ["lastSpawnDay", "lastPetDay", "lastTreatDay"]:
		if d.has(dk) and not _valid_num(d[dk]):
			return false
	if d.has("active"):
		if typeof(d["active"]) != TYPE_DICTIONARY:
			return false
		var act: Dictionary = d["active"]
		if not act.is_empty():
			if by_id(String(act.get("id", ""))).is_empty():
				return false
			if not _valid_num(act.get("spawnDay", 0)) or not _valid_num(act.get("expiresDay", 0)):
				return false
	if d.has("history") and typeof(d["history"]) != TYPE_ARRAY:
		return false
	return true


static func normalize_state(raw: Variant) -> Dictionary:
	var st := create_state()
	if typeof(raw) != TYPE_DICTIONARY:
		return st
	var d: Dictionary = raw
	st["spawnCount"] = maxi(0, int(d.get("spawnCount", 0)))
	st["resolvedCount"] = maxi(0, int(d.get("resolvedCount", 0)))
	st["petMood"] = clampi(int(d.get("petMood", 64)), 0, 100)
	st["petCount"] = maxi(0, int(d.get("petCount", 0)))
	st["treatCount"] = maxi(0, int(d.get("treatCount", 0)))
	for dk in ["lastSpawnDay", "lastPetDay", "lastTreatDay"]:
		if _valid_num(d.get(dk)):
			st[dk] = int(d[dk])
	if typeof(d.get("active")) == TYPE_DICTIONARY and not (d["active"] as Dictionary).is_empty():
		var act: Dictionary = d["active"]
		var vid := String(act.get("id", ""))
		if not by_id(vid).is_empty():
			var sd := maxi(0, int(act.get("spawnDay", 0)))
			var ed := maxi(sd, int(act.get("expiresDay", sd + STAY_DAYS)))
			st["active"] = {
				"id": vid,
				"spawnDay": sd,
				"expiresDay": ed,
				"ticker": String(act.get("ticker", "APLA")),
			}
	var hist: Array = []
	if typeof(d.get("history")) == TYPE_ARRAY:
		for h in d["history"]:
			if typeof(h) == TYPE_DICTIONARY:
				hist.append({
					"day": maxi(0, int(h.get("day", 0))),
					"id": String(h.get("id", "")),
					"choice": String(h.get("choice", "")),
				})
	if hist.size() > MAX_HISTORY:
		hist = hist.slice(hist.size() - MAX_HISTORY)
	st["history"] = hist
	return st


static func advance_day(office: Dictionary, day: int, seed_str: String,
		spotlight_ticker: String = "APLA", allow_spawn: bool = true) -> Dictionary:
	var st := ensure_state(office)
	# Gentle daily cat mood drift toward baseline 55 so daily pets feel cozy.
	var mood := int(st.get("petMood", 64))
	if mood > 55:
		st["petMood"] = maxi(55, mood - 4)
	elif mood < 45:
		st["petMood"] = mini(45, mood + 3)

	var expired_id := ""
	var act: Dictionary = st.get("active", {})
	if not act.is_empty() and day > int(act.get("expiresDay", 0)):
		expired_id = String(act.get("id", ""))
		st["active"] = {}

	if not allow_spawn or not (st["active"] as Dictionary).is_empty() or day < FIRST_SPAWN_DAY:
		return {"expired": expired_id, "spawned": {}}

	var elapsed := day - int(st.get("lastSpawnDay", -999))
	if elapsed < MIN_COOLDOWN_DAYS:
		return {"expired": expired_id, "spawned": {}}

	var count := int(st.get("spawnCount", 0))
	var rng := SmaRng.new("%s|floor-visitor|%d|%d" % [seed_str, day, count])
	var force_spawn := elapsed >= MAX_COOLDOWN_DAYS or (count == 0 and day >= FIRST_SPAWN_DAY + 1)
	if not force_spawn and rng.next() > 0.48:
		return {"expired": expired_id, "spawned": {}}

	var deck_idx := int(count / VISITORS.size())
	var slot := count % VISITORS.size()
	var order: Array = []
	for i in VISITORS.size():
		order.append(i)
	var shuffled := SmaRng.new("%s|visitor-deck|%d" % [seed_str, deck_idx]).shuffled(order)
	var def: Dictionary = VISITORS[int(shuffled[slot])]
	var spawned := {
		"id": String(def["id"]),
		"spawnDay": day,
		"expiresDay": day + STAY_DAYS,
		"ticker": spotlight_ticker if spotlight_ticker != "" else "APLA",
	}
	st["active"] = spawned
	st["lastSpawnDay"] = day
	st["spawnCount"] = count + 1
	return {"expired": expired_id, "spawned": spawned.duplicate()}


static func active_view(office: Dictionary, day: int) -> Dictionary:
	var raw: Variant = office.get("visitors", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var act: Dictionary = (raw as Dictionary).get("active", {})
	if act.is_empty():
		return {}
	var vid := String(act.get("id", ""))
	var def := by_id(vid)
	if def.is_empty():
		return {}
	return {
		"id": vid,
		"colorHex": String(def["colorHex"]),
		"hairHex": String(def["hairHex"]),
		"female": bool(def["female"]),
		"ticker": String(act.get("ticker", "APLA")),
		"spawnDay": int(act.get("spawnDay", day)),
		"expiresDay": int(act.get("expiresDay", day)),
		"daysLeft": maxi(0, int(act.get("expiresDay", day)) - day + 1),
		"choices": def["choices"],
	}


static func pet_view(office: Dictionary, day: int) -> Dictionary:
	var raw: Variant = office.get("visitors", {})
	var st: Dictionary = raw if typeof(raw) == TYPE_DICTIONARY else create_state()
	var mood := clampi(int(st.get("petMood", 64)), 0, 100)
	var tier := "ecstatic" if mood >= 85 else ("happy" if mood >= 60 else "sleepy")
	return {
		"mood": mood,
		"tier": tier,
		"petCount": int(st.get("petCount", 0)),
		"treatCount": int(st.get("treatCount", 0)),
		"canPet": int(st.get("lastPetDay", -999)) < day,
		"canTreat": int(st.get("lastTreatDay", -999)) < day,
		"treatCost": TREAT_COST,
	}


static func pet_cat(office: Dictionary, day: int) -> Dictionary:
	var st := ensure_state(office)
	if int(st.get("lastPetDay", -999)) >= day:
		return {"ok": false, "error": "visitor.pet.alreadyPet"}
	st["lastPetDay"] = day
	st["petCount"] = int(st.get("petCount", 0)) + 1
	st["petMood"] = mini(100, int(st.get("petMood", 64)) + 10)
	return {
		"ok": true,
		"mood": int(st["petMood"]),
		"composureDelta": 10.0,
		"intensityDelta": -8.0,
		"xp": 10,
	}


static func treat_cat(office: Dictionary, wallet: Dictionary, day: int) -> Dictionary:
	var st := ensure_state(office)
	if int(st.get("lastTreatDay", -999)) >= day:
		return {"ok": false, "error": "visitor.pet.alreadyTreat"}
	if not SmaWallet.charge(wallet, TREAT_COST, "pet_treat", day, false):
		return {"ok": false, "error": "wallet.insufficient"}
	st["lastTreatDay"] = day
	st["treatCount"] = int(st.get("treatCount", 0)) + 1
	st["petMood"] = mini(100, int(st.get("petMood", 64)) + 20)
	var chars := ["lin_lan", "gu_yan", "chen_xi", "lao_chen", "su_he"]
	var buddy := String(chars[(day + int(st["treatCount"])) % chars.size()])
	return {
		"ok": true,
		"cost": TREAT_COST,
		"mood": int(st["petMood"]),
		"composureDelta": 16.0,
		"intensityDelta": -12.0,
		"xp": 18,
		"bondChar": buddy,
		"bondGain": 3,
	}


static func resolve(office: Dictionary, wallet: Dictionary, choice_id: String,
		day: int, rank: int = 1, has_vip: bool = false) -> Dictionary:
	var st := ensure_state(office)
	var act: Dictionary = st.get("active", {})
	if act.is_empty():
		return {"ok": false, "error": "visitor.errorNone"}
	var vid := String(act.get("id", ""))
	var ticker := String(act.get("ticker", "APLA"))
	var def := by_id(vid)
	if def.is_empty():
		return {"ok": false, "error": "visitor.errorNone"}
	var chosen: Dictionary = {}
	for c in def.get("choices", []):
		if String(c["id"]) == choice_id:
			chosen = c
			break
	if chosen.is_empty():
		return {"ok": false, "error": "visitor.errorChoice"}

	var cost := float(chosen.get("walletCost", 0.0))
	if cost > 0.0 and not SmaWallet.charge(wallet, cost, "visitor", day, false):
		return {"ok": false, "error": "wallet.insufficient"}

	var vip_mult := 1.25 if has_vip else 1.0
	var wallet_gain := 0.0
	var xp := 18
	var rep := 0
	var composure_delta := 0.0
	var intensity_delta := 0.0
	var trust_delta := 0.0
	var bond_gains: Dictionary = {}
	var highlight_ticker := ""
	var headline := false

	match vid + ":" + choice_id:
		"reporter:interview":
			rep = 5
			xp = 28
			intensity_delta = 5.0
			bond_gains["lin_lan"] = 3
			headline = rank >= 3
		"reporter:off_record":
			composure_delta = 10.0
			intensity_delta = -6.0
			xp = 18
			bond_gains["su_he"] = 3
		"legend_pm:risk_tea":
			composure_delta = 16.0
			intensity_delta = -10.0
			xp = 30
			rep = 2
			bond_gains["lao_chen"] = 4
		"legend_pm:alpha_tip":
			wallet_gain = SmaFormat.round_to(120.0 * vip_mult, 2)
			xp = 22
			highlight_ticker = ticker
		"allocator:pitch_discipline":
			wallet_gain = SmaFormat.round_to((180.0 + float(clampi(rank, 1, 8)) * 35.0) * vip_mult, 2)
			rep = 4
			trust_delta = 3.0
			xp = 24
		"allocator:pitch_bold":
			rep = 6
			xp = 32
			intensity_delta = 6.0
			bond_gains["gu_yan"] = 4
		"quant_geek:swap_notes":
			xp = 28
			bond_gains["chen_xi"] = 5
			highlight_ticker = ticker
		"quant_geek:latency_tune":
			xp = 45
			rep = 5
			composure_delta = 6.0
			bond_gains["chen_xi"] = 4
		"inspector:open_books":
			rep = 5
			xp = 26
			composure_delta = 8.0
			trust_delta = 2.0
			bond_gains["su_he"] = 5
		"inspector:brief_chat":
			xp = 14
			composure_delta = 4.0
		"barista:treat_floor":
			composure_delta = 18.0
			intensity_delta = -10.0
			xp = 26
			for cid in ["lin_lan", "gu_yan", "chen_xi", "lao_chen", "su_he"]:
				bond_gains[cid] = 3
		_:
			composure_delta = 10.0
			intensity_delta = -6.0
			xp = 14

	if wallet_gain > 0.0:
		SmaWallet.credit(wallet, wallet_gain, "visitor", day)

	st["active"] = {}
	st["resolvedCount"] = int(st.get("resolvedCount", 0)) + 1
	var hist: Array = st.get("history", [])
	hist.append({"day": day, "id": vid, "choice": choice_id})
	if hist.size() > MAX_HISTORY:
		hist = hist.slice(hist.size() - MAX_HISTORY)
	st["history"] = hist

	return {
		"ok": true,
		"visitorId": vid,
		"choiceId": choice_id,
		"cost": cost,
		"walletGain": wallet_gain,
		"xp": xp,
		"rep": rep,
		"composureDelta": composure_delta,
		"intensityDelta": intensity_delta,
		"trustDelta": trust_delta,
		"bondGains": bond_gains,
		"highlightTicker": highlight_ticker,
		"headline": headline,
	}
