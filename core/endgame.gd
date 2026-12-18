## Pure endgame logic: seasonal/annual fund awards ceremony, 6-tier multi-ending
## career evaluator, cross-save New Game+ legacy archive, and Hall of Fame.
## Zero UI dependencies; 100% backward-compatible under SAVE_VERSION = 1.
class_name SmaEndgame
extends RefCounted

const AWARD_INTERVAL := 60
const MAX_AWARDS := 40
const MAX_HALL_OF_FAME := 12
const MIN_ARCHIVE_DAY := 10
const MAX_NG_WALLET_BONUS := 2500.0

const PRESET_IDS := [
	"standard", "bootstrap", "whipsaw",
	"crisis_gauntlet", "high_rates", "iron_fiduciary",
]

const ERA_MEDALS := {
	"standard": {"id":"standard", "titleKey":"era.standard", "descKey":"start.presetDesc.standard", "colorHex":"#59e1bb"},
	"bootstrap": {"id":"bootstrap", "titleKey":"era.bootstrap", "descKey":"start.presetDesc.bootstrap", "colorHex":"#ffc463"},
	"whipsaw": {"id":"whipsaw", "titleKey":"era.whipsaw", "descKey":"start.presetDesc.whipsaw", "colorHex":"#fb9586"},
	"high_rates": {"id":"high_rates", "titleKey":"era.high_rates", "descKey":"start.presetDesc.high_rates", "colorHex":"#8abaff"},
	"crisis_gauntlet": {"id":"crisis_gauntlet", "titleKey":"era.crisis_gauntlet", "descKey":"start.presetDesc.crisis_gauntlet", "colorHex":"#e8a6fa"},
	"iron_fiduciary": {"id":"iron_fiduciary", "titleKey":"era.iron_fiduciary", "descKey":"start.presetDesc.iron_fiduciary", "colorHex":"#e7d589"},
}

const ENDINGS := [
	{
		"id": "leverage_echo",
		"tier": "D",
		"colorHex": "#fb7185",
		"badge": "!",
		"priority": 110,
	},
	{
		"id": "iron_guardian",
		"tier": "S",
		"colorHex": "#2dd4bf",
		"badge": "◆",
		"priority": 100,
	},
	{
		"id": "legend_titan",
		"tier": "S",
		"colorHex": "#fbbf24",
		"badge": "★",
		"priority": 90,
	},
	{
		"id": "quant_architect",
		"tier": "A",
		"colorHex": "#38bdf8",
		"badge": "⚡",
		"priority": 80,
	},
	{
		"id": "boutique_master",
		"tier": "A",
		"colorHex": "#4ade80",
		"badge": "▲",
		"priority": 70,
	},
	{
		"id": "crisis_survivor",
		"tier": "B",
		"colorHex": "#f59e0b",
		"badge": "●",
		"priority": 60,
	},
	{
		"id": "steady_apprentice",
		"tier": "C",
		"colorHex": "#93c5fd",
		"badge": "▪",
		"priority": 10,
	},
]

const AWARD_TYPES := {
	"gold_podium": {"wallet": 3500.0, "trust": 8.0, "xp": 400, "trophy": true, "tone": "bull"},
	"silver_podium": {"wallet": 1800.0, "trust": 5.0, "xp": 240, "trophy": true, "tone": "milestone"},
	"iron_shield": {"wallet": 1400.0, "trust": 4.0, "xp": 200, "trophy": true, "tone": "milestone"},
	"lp_choice": {"wallet": 1200.0, "trust": 3.0, "xp": 180, "trophy": true, "tone": "bull"},
	"season_review": {"wallet": 400.0, "trust": 0.0, "xp": 80, "trophy": false, "tone": "wave"},
}


static func ending_ids() -> Array[String]:
	var ids: Array[String] = []
	for e in ENDINGS:
		ids.append(String(e["id"]))
	return ids


static func ending_def(ending_id: String) -> Dictionary:
	for e in ENDINGS:
		if String(e["id"]) == ending_id:
			return e
	return ENDINGS[ENDINGS.size() - 1]


# ---------------------------------------------------------------------------
# Seasonal / Annual Fund Awards Ceremony
# ---------------------------------------------------------------------------

static func normalize_awards(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for entry in raw:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = entry
		var season := maxi(1, int(d.get("season", 1)))
		var day := maxi(0, int(d.get("day", 0)))
		var rank := clampi(int(d.get("rank", 6)), 1, 10)
		var badges: Array = []
		var raw_b: Variant = d.get("badges", [])
		if typeof(raw_b) == TYPE_ARRAY:
			for b in raw_b:
				var bs := String(b)
				if AWARD_TYPES.has(bs) and not badges.has(bs):
					badges.append(bs)
		if badges.is_empty():
			badges.append("season_review")
		var ret := float(d.get("fundReturnPct", 0.0))
		var dd := float(d.get("drawdownPct", 0.0))
		var prize := maxf(0.0, float(d.get("walletPrize", 0.0)))
		out.append({
			"season": season,
			"day": day,
			"annual": bool(d.get("annual", season % 4 == 0)),
			"rank": rank,
			"totalPeers": clampi(int(d.get("totalPeers", 6)), 1, 12),
			"badges": badges,
			"fundReturnPct": SmaFormat.round_to(ret if is_finite(ret) else 0.0, 2),
			"drawdownPct": SmaFormat.round_to(maxf(0.0, dd if is_finite(dd) else 0.0), 2),
			"avgTrust": SmaFormat.round_to(clampf(float(d.get("avgTrust", 70.0)), 0.0, 100.0), 1),
			"walletPrize": SmaFormat.round_to(prize if is_finite(prize) else 0.0, 2),
			"trophyCount": maxi(0, int(d.get("trophyCount", _count_trophies_in_badges(badges)))),
		})
	if out.size() > MAX_AWARDS:
		out = out.slice(out.size() - MAX_AWARDS)
	return out


static func is_valid_awards(raw: Variant) -> bool:
	if raw == null:
		return true
	if typeof(raw) != TYPE_ARRAY:
		return false
	for entry in raw:
		if typeof(entry) != TYPE_DICTIONARY:
			return false
		var badges: Variant = (entry as Dictionary).get("badges", [])
		if typeof(badges) != TYPE_ARRAY:
			return false
		for b in badges:
			if not AWARD_TYPES.has(String(b)):
				return false
	return true


static func _count_trophies_in_badges(badges: Array) -> int:
	var n := 0
	for b in badges:
		var spec: Dictionary = AWARD_TYPES.get(String(b), {})
		if bool(spec.get("trophy", false)):
			n += 1
	return n


static func total_fund_trophies(fund: Dictionary) -> int:
	var total := 0
	for entry in fund.get("awards", []):
		if typeof(entry) == TYPE_DICTIONARY:
			total += int((entry as Dictionary).get("trophyCount", 0))
	return total


static func has_award_badge(fund: Dictionary, badge_id: String) -> bool:
	for entry in fund.get("awards", []):
		if typeof(entry) == TYPE_DICTIONARY and ((entry as Dictionary).get("badges", []) as Array).has(badge_id):
			return true
	return false


static func days_until_next_award(fund: Dictionary, day: int) -> int:
	if String(fund.get("status", "none")) != "active":
		return AWARD_INTERVAL
	var created := int(fund.get("createdDay", day)) if fund.get("createdDay") != null else day
	var last_day := int(fund.get("lastAwardDay", created))
	if last_day < created:
		last_day = created
	return maxi(0, last_day + AWARD_INTERVAL - day)


static func average_client_trust(fund: Dictionary) -> float:
	var clients: Array = fund.get("clients", [])
	if clients.is_empty():
		return 0.0
	var sum := 0.0
	var count := 0
	for c in clients:
		if typeof(c) == TYPE_DICTIONARY:
			sum += float((c as Dictionary).get("trust", 65.0))
			count += 1
	return SmaFormat.round_to(sum / float(count), 1) if count > 0 else 0.0


static func evaluate_season_award(fund: Dictionary, wallet: Dictionary,
		metrics: Dictionary, peer_rows: Array, day: int) -> Dictionary:
	if String(fund.get("status", "none")) != "active" or metrics.is_empty():
		return {}
	var created := int(fund.get("createdDay", day)) if fund.get("createdDay") != null else day
	var last_day := int(fund.get("lastAwardDay", created))
	if last_day < created:
		last_day = created
	if day < last_day + AWARD_INTERVAL:
		return {}

	var awards: Array = fund.get("awards", []) if typeof(fund.get("awards")) == TYPE_ARRAY else []
	var season := awards.size() + 1
	var annual := season % 4 == 0
	var fund_ret := float(metrics.get("totalReturn", 0.0))
	var dd := maxf(0.0, float(metrics.get("drawdown", 0.0)))
	var avg_trust := average_client_trust(fund)
	var risk_days := int(fund.get("riskBreachDays", 0))

	var standings: Array = []
	for p in peer_rows:
		if typeof(p) == TYPE_DICTIONARY:
			standings.append({"id": String(p.get("id", "")), "ret": float(p.get("totalReturn", 0.0))})
	standings.append({"id": "__player__", "ret": fund_ret})
	standings.sort_custom(func(a, b): return float(a["ret"]) > float(b["ret"]))
	var rank := standings.size()
	for i in standings.size():
		if String(standings[i]["id"]) == "__player__":
			rank = i + 1
			break

	var badges: Array = []
	if rank == 1:
		badges.append("gold_podium")
	elif rank <= 3:
		badges.append("silver_podium")
	if dd <= 8.0 and risk_days == 0:
		badges.append("iron_shield")
	if avg_trust >= 85.0:
		badges.append("lp_choice")
	if badges.is_empty():
		badges.append("season_review")

	var wallet_prize := 0.0
	var trust_delta := 0.0
	var xp_total := 0
	var best_tone := "wave"
	for b in badges:
		var spec: Dictionary = AWARD_TYPES[String(b)]
		wallet_prize += float(spec["wallet"])
		trust_delta += float(spec["trust"])
		xp_total += int(spec["xp"])
		if String(spec["tone"]) == "bull":
			best_tone = "bull"
		elif String(spec["tone"]) == "milestone" and best_tone == "wave":
			best_tone = "milestone"
	if annual:
		wallet_prize = SmaFormat.round_to(wallet_prize * 1.5, 2)
		xp_total = int(round(float(xp_total) * 1.5))

	if wallet is Dictionary and wallet_prize > 0.0:
		SmaWallet.credit(wallet, wallet_prize, "fund_award", day)
	if trust_delta > 0.0:
		for c in fund.get("clients", []):
			if typeof(c) == TYPE_DICTIONARY:
				c["trust"] = SmaFormat.round_to(clampf(float(c.get("trust", 65.0)) + trust_delta, 0.0, 100.0), 1)
	if badges.has("lp_choice"):
		var nav := maxf(250000.0, float(metrics.get("nav", fund.get("initialAum", 250000.0))))
		var cands: Array = fund.get("candidates", [])
		if cands.size() >= SmaFundEvents.MAX_CANDIDATES:
			cands.pop_back()
		cands.insert(0, {
			"id": "award_s%d_%d" % [season, day],
			"name": "Crown Laurel Endowment",
			"typeKey": "fund.clientType.endowment",
			"risk": "low",
			"horizon": "veryLong",
			"liquidity": "low",
			"principal": SmaFormat.round_to(clampf(nav * 0.25, 260000.0, 750000.0), 2),
		})
		fund["candidates"] = cands

	var record := {
		"season": season,
		"day": day,
		"annual": annual,
		"rank": rank,
		"totalPeers": standings.size(),
		"badges": badges,
		"primaryBadge": String(badges[0]),
		"fundReturnPct": SmaFormat.round_to(fund_ret, 2),
		"drawdownPct": SmaFormat.round_to(dd, 2),
		"avgTrust": avg_trust,
		"walletPrize": SmaFormat.round_to(wallet_prize, 2),
		"trustDelta": SmaFormat.round_to(trust_delta, 1),
		"xp": xp_total,
		"trophyCount": _count_trophies_in_badges(badges),
		"tone": best_tone,
	}
	awards.append(record)
	if awards.size() > MAX_AWARDS:
		awards = awards.slice(awards.size() - MAX_AWARDS)
	fund["awards"] = awards
	fund["lastAwardDay"] = day

	var log_events: Array = fund.get("events", [])
	log_events.insert(0, {
		"day": day,
		"type": "award",
		"season": season,
		"rank": rank,
		"badge": String(badges[0]),
		"amount": wallet_prize,
	})
	if log_events.size() > 40:
		log_events.resize(40)
	fund["events"] = log_events
	return record


# ---------------------------------------------------------------------------
# Multi-Ending Career Evaluator
# ---------------------------------------------------------------------------

static func can_archive_career(snapshot: Dictionary) -> bool:
	return bool(snapshot.get("graduated",false)) or int(snapshot.get("day", 0)) >= MIN_ARCHIVE_DAY \
		or int(snapshot.get("mandatesDone", 0)) >= 1 \
		or bool(snapshot.get("blackFridayDone", false)) \
		or bool(snapshot.get("fundActive", false))


static func _ending_status(ending_id: String, s: Dictionary) -> Dictionary:
	var rank := int(s.get("careerRank", 1))
	var day := int(s.get("day", 0))
	var ret := float(s.get("netReturnPct", 0.0))
	var dd := float(s.get("maxDrawdownPct", 0.0))
	var fund_active := bool(s.get("fundActive", false))
	var fund_ret := float(s.get("fundReturnPct", 0.0))
	var bf_done := bool(s.get("blackFridayDone", false))
	var mandates := int(s.get("mandatesDone", 0))
	var prestige := int(s.get("prestigeCount", 0))
	var avg_trust := float(s.get("avgTrust", 0.0))
	var has_gold := bool(s.get("hasGoldPodium", false))
	var has_shield := bool(s.get("hasIronShield", false))
	var has_cluster := bool(s.get("hasQuantCluster", false))
	var live_bots := int(s.get("liveBots", 0))
	var quant_plan := bool(s.get("quantPlanEnabled", false))

	var hits := 0
	var total := 1
	var qualified := false
	var attack := str(s.get("crisisChoiceFlag","")) == "attack"
	var low := str(s.get("clientTrustFlag","")) == "low"
	match ending_id:
		"leverage_echo":
			qualified = attack and (low or s.get("fundCloseReason","") in ["drawdown","leverage","unpaidRedemption"])
			hits = int(qualified)
		"legend_titan":
			total = 4
			var c1 := fund_active and rank >= 6
			var c2 := has_gold or fund_ret >= 12.0 or ret >= 25.0
			var c3 := dd <= 15.0
			var c4 := prestige >= 2
			hits = int(c1) + int(c2) + int(c3) + int(c4)
			qualified = c1 and c2 and c3 and c4
		"iron_guardian":
			total = 4
			var c1 := bf_done and not low and not attack
			var c2 := rank >= 5
			var c3 := dd <= 8.0
			var c4 := has_shield or avg_trust >= 82.0 or mandates >= 2
			hits = int(c1) + int(c2) + int(c3) + int(c4)
			qualified = c1 and c2 and c3 and c4
		"quant_architect":
			total = 3
			var c1 := has_cluster or live_bots >= 2 or quant_plan
			var c2 := rank >= 4
			var c3 := ret >= 0.0
			hits = int(c1) + int(c2) + int(c3)
			qualified = c1 and c2 and c3
		"boutique_master":
			total = 2
			var c1 := fund_active or mandates >= 3 or rank >= 5
			var c2 := ret >= 0.0
			hits = int(c1) + int(c2)
			qualified = c1 and c2
		"crisis_survivor":
			total = 1
			qualified = bf_done or mandates >= 1 or day >= 30
			hits = 1 if qualified else 0
		_:
			total = 1
			hits = 1
			qualified = true
	return {
		"qualified": qualified,
		"hits": hits,
		"total": total,
		"progressPct": int(round(float(hits) / float(maxi(1, total)) * 100.0)),
	}


static func evaluate_ending(snapshot: Dictionary) -> Dictionary:
	for spec in ENDINGS:
		var eid := String(spec["id"])
		var st := _ending_status(eid, snapshot)
		if bool(st["qualified"]):
			return {
				"id": eid,
				"trueSeal": eid=="iron_guardian" and snapshot.get("clientTrustFlag")=="high" and bool(snapshot.get("linLanTruthUnlocked",false)),
				"tier": String(spec["tier"]),
				"colorHex": String(spec["colorHex"]),
				"badge": String(spec["badge"]),
				"titleKey": "ending.%s.title" % eid,
				"epilogueKey": "ending.%s.epilogue" % eid,
				"reqKey": "ending.%s.req" % eid,
				"progressPct": 100,
			}
	var fallback: Dictionary = ENDINGS[ENDINGS.size() - 1]
	var fid := String(fallback["id"])
	return {
		"id": fid,
		"tier": String(fallback["tier"]),
		"colorHex": String(fallback["colorHex"]),
		"badge": String(fallback["badge"]),
		"titleKey": "ending.%s.title" % fid,
		"epilogueKey": "ending.%s.epilogue" % fid,
		"reqKey": "ending.%s.req" % fid,
		"progressPct": 100,
	}


static func evaluate_all_progress(snapshot: Dictionary, legacy: Dictionary = {}) -> Array[Dictionary]:
	var unlocked: Array = legacy.get("unlockedEndings", []) if typeof(legacy) == TYPE_DICTIONARY else []
	var current_id := String(evaluate_ending(snapshot)["id"])
	var rows: Array[Dictionary] = []
	for spec in ENDINGS:
		var eid := String(spec["id"])
		var st := _ending_status(eid, snapshot)
		rows.append({
			"id": eid,
			"tier": String(spec["tier"]),
			"colorHex": String(spec["colorHex"]),
			"badge": String(spec["badge"]),
			"titleKey": "ending.%s.title" % eid,
			"epilogueKey": "ending.%s.epilogue" % eid,
			"reqKey": "ending.%s.req" % eid,
			"qualified": bool(st["qualified"]),
			"isCurrent": eid == current_id,
			"archived": unlocked.has(eid),
			"hits": int(st["hits"]),
			"total": int(st["total"]),
			"progressPct": int(st["progressPct"]),
		})
	return rows


# ---------------------------------------------------------------------------
# Cross-Save New Game+ Legacy & Hall of Fame
# ---------------------------------------------------------------------------

static func create_legacy() -> Dictionary:
	return {
		"cycle": 0,
		"unlockedEndings": [],
		"unlockedCutscenes": [],
		"unlockedCharacterCgs": [],
		"unlockedMainCgs": [],
		"unlockedSeason2Cgs": [],
		"unlockedModifierSeals": [],
		"unlockedEraMedals": [],
		"eraMedals": {},
		"totalTrophies": 0,
		"bestReturnPct": 0.0,
		"bestEquity": 0.0,
		"bestAum": 0.0,
		"longestDays": 0,
		"hallOfFame": [],
	}


static func award_era(legacy: Dictionary, id: String) -> bool:
	if not ERA_MEDALS.has(id) or id in legacy.unlockedEraMedals:
		return false
	legacy.unlockedEraMedals.append(id)
	legacy.eraMedals[id] = true
	return true


static func restore_character_cgs(legacy: Dictionary, bonds: Variant) -> bool:
	if not bonds is Dictionary or not bonds.get("completedStories") is Array:
		return false
	var changed := false
	for spec in SmaDeskBonds.CHARACTERS:
		if spec.storyId in bonds.completedStories and spec.id not in legacy.unlockedCharacterCgs:
			legacy.unlockedCharacterCgs.append(spec.id)
			changed = true
	return changed


static func restore_main_cgs(legacy: Dictionary, seen: Variant, chapter: Variant = 0) -> bool:
	var count: int = legacy.unlockedMainCgs.size()
	var reached := int(chapter) if chapter is float or chapter is int else 0
	for spec in SmaProtagonist.MAIN_CGS:
		if reached >= spec.chapter and spec.id not in legacy.unlockedMainCgs:
			legacy.unlockedMainCgs.append(spec.id)
	if seen is Dictionary or seen is Array:
		for story in seen:
			if seen is Dictionary and not seen[story]: continue
			var id := SmaProtagonist.main_still(str(story))
			if id != "" and id not in legacy.unlockedMainCgs:
				legacy.unlockedMainCgs.append(id)
	return count != legacy.unlockedMainCgs.size()


static func restore_season2_cgs(legacy: Dictionary, seen: Variant) -> bool:
	if not legacy.has("unlockedSeason2Cgs") or not (legacy["unlockedSeason2Cgs"] is Array):
		legacy["unlockedSeason2Cgs"] = []
	var count: int = legacy.unlockedSeason2Cgs.size()
	if seen is Dictionary or seen is Array:
		for story in seen:
			if seen is Dictionary and not seen[story]: continue
			var id := SmaProtagonist.season2_still(str(story))
			if id != "" and id not in legacy.unlockedSeason2Cgs:
				legacy.unlockedSeason2Cgs.append(id)
	return count != legacy.unlockedSeason2Cgs.size()


static func normalize_legacy(raw: Variant, seen: Dictionary = {}) -> Dictionary:
	var state := create_legacy()
	if typeof(raw) != TYPE_DICTIONARY:
		return state
	var d: Dictionary = raw
	if d.get("unlockedModifierSeals") is Array:
		for id in SmaChallengeModifiers.MODIFIERS.keys() + SmaChallengeModifiers.TIERS:
			if id in d.unlockedModifierSeals: state.unlockedModifierSeals.append(id)
	if d.get("unlockedMainCgs") is Array:
		var valid_stills := SmaProtagonist.MAIN_CGS.map(func(spec): return spec.id)
		for id in d.unlockedMainCgs:
			if id in valid_stills and id not in state.unlockedMainCgs:
				state.unlockedMainCgs.append(id)
	if d.get("unlockedSeason2Cgs") is Array:
		var valid_s2 := SmaProtagonist.SEASON2_CGS.map(func(spec): return spec.id)
		for id in d.unlockedSeason2Cgs:
			if id in valid_s2 and id not in state.unlockedSeason2Cgs:
				state.unlockedSeason2Cgs.append(id)
	restore_main_cgs(state, seen)
	restore_main_cgs(state, d.get("seen"), d.get("chapter"))
	restore_season2_cgs(state, seen)
	restore_season2_cgs(state, d.get("seen"))
	if d.get("unlockedCharacterCgs") is Array:
		for spec in SmaDeskBonds.CHARACTERS:
			if spec.id in d.unlockedCharacterCgs:
				state.unlockedCharacterCgs.append(spec.id)
	restore_character_cgs(state, d.get("bonds"))
	for id in ERA_MEDALS:
		if (d.get("unlockedEraMedals") is Array and id in d.unlockedEraMedals) or (d.get("eraMedals") is Dictionary and d.eraMedals.get(id,false)):
			award_era(state, id)
	for key in ["runs", "hallOfFame"]:
		if d.get(key) is Array:
			for run in d[key]:
				if run is Dictionary:
					award_era(state, str(run.get("presetId","standard")))
					restore_character_cgs(state, run.get("bonds"))
					restore_main_cgs(state, run.get("seen"), run.get("chapter", run.get("chapterReached", 0)))
	state["unlockedCutscenes"] = SmaProtagonist.films(d.get("unlockedCutscenes"))
	for eid in (d.unlockedEndings if d.get("unlockedEndings") is Array else []):
		if eid not in ending_ids():
			continue
		var film:String = "ending_"+("crisis_survivor" if eid=="steady_apprentice" else eid)
		if film not in state.unlockedCutscenes:
			state.unlockedCutscenes.append(film)
	state["cycle"] = maxi(0, int(d.get("cycle", 0)))
	state["totalTrophies"] = maxi(0, int(d.get("totalTrophies", 0)))
	state["longestDays"] = maxi(0, int(d.get("longestDays", 0)))
	for fk in ["bestReturnPct", "bestEquity", "bestAum"]:
		var v: Variant = d.get(fk, 0.0)
		if typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v)):
			state[fk] = SmaFormat.round_to(float(v), 2)
	var valid_ids := ending_ids()
	var unlocked: Array = []
	var raw_u: Variant = d.get("unlockedEndings", [])
	if typeof(raw_u) == TYPE_ARRAY:
		for e in raw_u:
			var es := String(e)
			if valid_ids.has(es) and not unlocked.has(es):
				unlocked.append(es)
	state["unlockedEndings"] = unlocked
	var hof: Array = []
	var raw_h: Variant = d.get("hallOfFame", [])
	if typeof(raw_h) == TYPE_ARRAY:
		for item in raw_h:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var r: Dictionary = item
			var eid := String(r.get("endingId", "steady_apprentice"))
			if not valid_ids.has(eid):
				eid = "steady_apprentice"
			var pid := String(r.get("presetId", "standard"))
			if not PRESET_IDS.has(pid):
				pid = "standard"
			hof.append({
				"playerName": String(r.get("playerName", "Trader")).substr(0, 32),
				"endingId": eid,
				"tier": String(ending_def(eid)["tier"]),
				"presetId": pid,
				"cycle": maxi(1, int(r.get("cycle", 1))),
				"day": maxi(0, int(r.get("day", 0))),
				"date": String(r.get("date", "")),
				"equity": SmaFormat.round_to(maxf(0.0, float(r.get("equity", 0.0))), 2),
				"returnPct": SmaFormat.round_to(float(r.get("returnPct", 0.0)), 2),
				"maxDrawdownPct": SmaFormat.round_to(maxf(0.0, float(r.get("maxDrawdownPct", 0.0))), 2),
				"fundAum": SmaFormat.round_to(maxf(0.0, float(r.get("fundAum", 0.0))), 2),
				"trophies": maxi(0, int(r.get("trophies", 0))),
				"boardroomResolved": maxi(0, int(r.get("boardroomResolved", 0))),
			})
	if hof.size() > MAX_HALL_OF_FAME:
		hof = hof.slice(0, MAX_HALL_OF_FAME)
	state["hallOfFame"] = hof
	return state


static func ng_plus_wallet_bonus(legacy: Dictionary) -> float:
	if typeof(legacy) != TYPE_DICTIONARY:
		return 0.0
	var cycle := maxi(0, int(legacy.get("cycle", 0)))
	var unlocked_count := (legacy.get("unlockedEndings", []) as Array).size()
	if cycle == 0 and unlocked_count == 0:
		return 0.0
	var bonus := float(unlocked_count) * 350.0 + float(mini(3, cycle)) * 200.0
	return SmaFormat.round_to(minf(MAX_NG_WALLET_BONUS, bonus), 2)


static func record_run(legacy: Dictionary, snapshot: Dictionary) -> Dictionary:
	var norm := normalize_legacy(legacy)
	var ending := evaluate_ending(snapshot)
	var eid := String(ending["id"])
	var next_cycle := int(norm["cycle"]) + 1
	norm["cycle"] = next_cycle
	var newly_unlocked := not (norm["unlockedEndings"] as Array).has(eid)
	if newly_unlocked:
		(norm["unlockedEndings"] as Array).append(eid)
	var trophies := maxi(0, int(snapshot.get("trophies", 0)))
	norm["totalTrophies"] = int(norm["totalTrophies"]) + trophies
	var ret := float(snapshot.get("netReturnPct", 0.0))
	var eq := maxf(0.0, float(snapshot.get("equity", 0.0)))
	var aum := maxf(0.0, float(snapshot.get("fundAum", 0.0)))
	var days := maxi(0, int(snapshot.get("day", 0))) + 1
	if next_cycle == 1 or ret > float(norm["bestReturnPct"]):
		norm["bestReturnPct"] = SmaFormat.round_to(ret, 2)
	if eq > float(norm["bestEquity"]):
		norm["bestEquity"] = SmaFormat.round_to(eq, 2)
	if aum > float(norm["bestAum"]):
		norm["bestAum"] = SmaFormat.round_to(aum, 2)
	if days > int(norm["longestDays"]):
		norm["longestDays"] = days
	var pid := String(snapshot.get("presetId", "standard"))
	if not PRESET_IDS.has(pid):
		pid = "standard"
	award_era(norm, pid)
	var mods := SmaChallengeModifiers.normalize_list(snapshot.get("activeModifiers"))
	if not mods.is_empty():
		mods.append(SmaChallengeModifiers.tier_for_count(mods.size()))
		for id in mods:
			if id not in norm.unlockedModifierSeals: norm.unlockedModifierSeals.append(id)
	var entry := {
		"playerName": String(snapshot.get("playerName", "Trader")).substr(0, 32),
		"endingId": eid,
		"tier": String(ending["tier"]),
		"presetId": pid,
		"cycle": next_cycle,
		"day": days,
		"date": String(snapshot.get("date", "")),
		"equity": SmaFormat.round_to(eq, 2),
		"returnPct": SmaFormat.round_to(ret, 2),
		"maxDrawdownPct": SmaFormat.round_to(maxf(0.0, float(snapshot.get("maxDrawdownPct", 0.0))), 2),
		"fundAum": SmaFormat.round_to(aum, 2),
		"trophies": trophies,
		"boardroomResolved": maxi(0, int(snapshot.get("boardroomResolved", 0))),
	}
	var hof: Array = norm["hallOfFame"]
	hof.insert(0, entry)
	if hof.size() > MAX_HALL_OF_FAME:
		hof.resize(MAX_HALL_OF_FAME)
	norm["hallOfFame"] = hof
	for k in norm.keys():
		legacy[k] = norm[k]
	return {
		"ending": ending,
		"entry": entry,
		"newlyUnlocked": newly_unlocked,
		"cycle": next_cycle,
		"nextWalletBonus": ng_plus_wallet_bonus(norm),
	}
