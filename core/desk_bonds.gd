## Pure logic for Trading Floor Character Bonds / Affinity & Side-Story unlocks.
## Tracks relationships with Lin Lan, Gu Yan, Chen Xi, Lao Chen, and Su He,
## cooldown-gated desk conversations, Lv.3 passive perks, and playable chapters.
## Zero UI dependencies; 100% backward-compatible under SAVE_VERSION = 1.
class_name SmaDeskBonds
extends RefCounted

const MAX_AFFINITY := 100
const TALK_COOLDOWN := 2
const TALK_GAIN := 12
const TALK_XP := 55

const CHARACTERS := [
	{"id":"zhou_heng","colorHex":"#b08d57","portrait":"res://assets/portraits/pixel/zhou_heng.png",
		"storyId":"zhou_heng_cycle_notes","storyMinAffinity":100,"perkKey":"bond.perk.zhou_heng"},
	{"id":"wang","colorHex":"#c7a76b","portrait":"res://assets/portraits/pixel/wang.png",
		"storyId":"wang_tea_and_ledger","storyMinAffinity":100,"perkKey":"bond.perk.wang"},
	{
		"id": "lin_lan",
		"colorHex": "#fbbf24",
		"portrait": "res://assets/portraits/pixel/lin_lan.png",
		"storyId": "lin_lan_partner_talk",
		"storyMinAffinity": 25,
		"perkKey": "bond.perk.lin_lan",
	},
	{
		"id": "gu_yan",
		"colorHex": "#d98c5f",
		"portrait": "res://assets/portraits/pixel/gu_yan.png",
		"storyId": "gu_comeback",
		"storyMinAffinity": 20,
		"perkKey": "bond.perk.gu_yan",
	},
	{
		"id": "chen_xi",
		"colorHex": "#6fa8dc",
		"portrait": "res://assets/portraits/pixel/chen_xi.png",
		"storyId": "chen_factor_lab",
		"storyMinAffinity": 20,
		"perkKey": "bond.perk.chen_xi",
	},
	{
		"id": "lao_chen",
		"colorHex": "#4ade80",
		"portrait": "res://assets/portraits/pixel/lao_chen.png",
		"storyId": "lao_chen_crash_tea",
		"storyMinAffinity": 20,
		"perkKey": "bond.perk.lao_chen",
	},
	{
		"id": "su_he",
		"colorHex": "#2dd4bf",
		"portrait": "res://assets/portraits/pixel/su_he.png",
		"storyId": "su_he_stress_test",
		"storyMinAffinity": 20,
		"perkKey": "bond.perk.su_he",
	},
]

const RANK_THRESHOLDS := [0, 25, 55, 85]


static func character_ids() -> Array[String]:
	var ids: Array[String] = []
	for c in CHARACTERS:
		ids.append(String(c["id"]))
	return ids


static func character_def(char_id: String) -> Dictionary:
	for c in CHARACTERS:
		if String(c["id"]) == char_id:
			return c
	return {}


static func create_state() -> Dictionary:
	var points := {}
	for c in CHARACTERS:
		points[String(c["id"])] = 0
	return {
		"points": points,
		"lastTalkDay": {},
		"talkCount": {},
		"completedStories": [],
	}


static func normalize_state(raw: Variant) -> Dictionary:
	var out := create_state()
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = raw
	var valid := character_ids()
	var raw_pts: Variant = d.get("points", {})
	if typeof(raw_pts) == TYPE_DICTIONARY:
		for cid in valid:
			var v: Variant = (raw_pts as Dictionary).get(cid, 0)
			if typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v)):
				out["points"][cid] = clampi(int(v), 0, MAX_AFFINITY)
	var raw_lt: Variant = d.get("lastTalkDay", {})
	if typeof(raw_lt) == TYPE_DICTIONARY:
		for cid in valid:
			if (raw_lt as Dictionary).has(cid):
				var v: Variant = (raw_lt as Dictionary)[cid]
				if typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v)):
					out["lastTalkDay"][cid] = int(v)
	var raw_tc: Variant = d.get("talkCount", {})
	if typeof(raw_tc) == TYPE_DICTIONARY:
		for cid in valid:
			if (raw_tc as Dictionary).has(cid):
				out["talkCount"][cid] = maxi(0, int((raw_tc as Dictionary)[cid]))
	var valid_stories: Array[String] = []
	for c in CHARACTERS:
		valid_stories.append(String(c["storyId"]))
	var raw_cs: Variant = d.get("completedStories", [])
	if typeof(raw_cs) == TYPE_ARRAY:
		var clean: Array = []
		for sid in raw_cs:
			var ss := String(sid)
			if valid_stories.has(ss) and not clean.has(ss):
				clean.append(ss)
		out["completedStories"] = clean
	return out


static func is_valid(raw: Variant) -> bool:
	if raw == null:
		return true
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = raw
	if d.is_empty():
		return true
	if d.has("points") and typeof(d["points"]) != TYPE_DICTIONARY:
		return false
	if d.has("lastTalkDay") and typeof(d["lastTalkDay"]) != TYPE_DICTIONARY:
		return false
	if d.has("completedStories") and typeof(d["completedStories"]) != TYPE_ARRAY:
		return false
	return true


static func ensure_state(career: Dictionary) -> Dictionary:
	if typeof(career.get("bonds")) != TYPE_DICTIONARY \
			or not (career["bonds"] as Dictionary).has("points"):
		career["bonds"] = normalize_state(career.get("bonds"))
	return career["bonds"]


static func affinity(bonds: Dictionary, char_id: String) -> int:
	if typeof(bonds) != TYPE_DICTIONARY:
		return 0
	var pts: Variant = bonds.get("points", {})
	if typeof(pts) != TYPE_DICTIONARY:
		return 0
	return clampi(int((pts as Dictionary).get(char_id, 0)), 0, MAX_AFFINITY)


static func rank_for_points(pts: int) -> int:
	var r := 1
	for idx in RANK_THRESHOLDS.size():
		if pts >= int(RANK_THRESHOLDS[idx]):
			r = idx + 1
	return r


static func rank(bonds: Dictionary, char_id: String) -> int:
	return rank_for_points(affinity(bonds, char_id))


static func add_affinity(bonds: Dictionary, char_id: String, delta: int) -> Dictionary:
	if character_def(char_id).is_empty():
		return {"changed": false}
	var pts_map: Dictionary = bonds.get("points", {})
	var before := clampi(int(pts_map.get(char_id, 0)), 0, MAX_AFFINITY)
	var after := clampi(before + delta, 0, MAX_AFFINITY)
	pts_map[char_id] = after
	bonds["points"] = pts_map
	return {
		"changed": after != before,
		"before": before,
		"after": after,
		"rankBefore": rank_for_points(before),
		"rankAfter": rank_for_points(after),
		"rankedUp": rank_for_points(after) > rank_for_points(before),
	}


static func talk_cooldown_remaining(bonds: Dictionary, char_id: String, day: int) -> int:
	var lt: Variant = bonds.get("lastTalkDay", {})
	if typeof(lt) != TYPE_DICTIONARY or not (lt as Dictionary).has(char_id):
		return 0
	return maxi(0, int((lt as Dictionary)[char_id]) + TALK_COOLDOWN - day)


static func talk(bonds: Dictionary, char_id: String, day: int) -> Dictionary:
	if character_def(char_id).is_empty():
		return {"ok": false, "error": "deskBond.errorUnknown"}
	var rem := talk_cooldown_remaining(bonds, char_id, day)
	if rem > 0:
		return {"ok": false, "error": "bond.errorCooldown", "remaining": rem}
	var res := add_affinity(bonds, char_id, TALK_GAIN)
	bonds["lastTalkDay"][char_id] = day
	var tc := int(bonds["talkCount"].get(char_id, 0))
	bonds["talkCount"][char_id] = tc + 1
	return {
		"ok": true,
		"charId": char_id,
		"gain": TALK_GAIN,
		"xp": TALK_XP,
		"points": int(res["after"]),
		"rank": int(res["rankAfter"]),
		"rankedUp": bool(res["rankedUp"]),
		"quoteKey": "bond.quote.%s.%d" % [char_id, tc % 3],
	}


static func can_launch_story(bonds: Dictionary, char_id: String, context: Dictionary = {}) -> bool:
	var spec := character_def(char_id)
	if spec.is_empty():
		return false
	var pts := affinity(bonds, char_id)
	if context.get("sideQuests",{}).get("sq_"+char_id,{}).get("status")=="completed":
		return true
	if char_id in ["zhou_heng","wang"]:
		return false
	if pts >= int(spec["storyMinAffinity"]):
		return true
	match char_id:
		"gu_yan":
			return bool(context.get("guMarginSeen", false))
		"chen_xi":
			return int(context.get("reportsCount", 0)) >= 1
		"lao_chen":
			return int(context.get("day", 0)) >= 10
		"su_he":
			return int(context.get("mandatesDone", 0)) >= 1
		"lin_lan":
			return int(context.get("careerRank", 1)) >= 4 or bool(context.get("fundActive", false))
	return false


static func is_story_completed(bonds: Dictionary, char_id: String) -> bool:
	var spec := character_def(char_id)
	if spec.is_empty():
		return false
	return (bonds.get("completedStories", []) as Array).has(String(spec["storyId"]))


static func mark_story_completed(bonds: Dictionary, story_id: String) -> Dictionary:
	for c in CHARACTERS:
		if String(c["storyId"]) == story_id:
			var done: Array = bonds.get("completedStories", [])
			var first_time := not done.has(story_id)
			if first_time:
				done.append(story_id)
				bonds["completedStories"] = done
			var cid := String(c["id"])
			var bonus_pts := 18 if cid != "lin_lan" else 20
			var gain := add_affinity(bonds, cid, bonus_pts) if first_time else {"rankedUp": false, "after": affinity(bonds, cid), "rankAfter": rank(bonds, cid)}
			return {
				"ok": true,
				"charId": cid,
				"firstTime": first_time,
				"gain": bonus_pts if first_time else 0,
				"rankedUp": bool(gain.get("rankedUp", false)),
				"rank": int(gain.get("rankAfter", 1)),
			}
	return {"ok": false}


## Pure passive synergy bonuses granted when characters reach Lv.3 (55+ affinity).
## Never injects trading cash; only affects XP, research fee, trust, & private alloc.
static func active_perks(bonds: Dictionary) -> Dictionary:
	var gu_lv3 := rank(bonds, "gu_yan") >= 3
	var chen_lv3 := rank(bonds, "chen_xi") >= 3
	var lao_lv3 := rank(bonds, "lao_chen") >= 3
	var su_lv3 := rank(bonds, "su_he") >= 3
	var lin_lv3 := rank(bonds, "lin_lan") >= 3
	return {
		"xpBonusPct": 5 if gu_lv3 else 0,
		"researchBonusPct": (10 if chen_lv3 else 0) + (5 if rank(bonds,"zhou_heng")>=3 else 0),
		"clientTrustBonus": (3 if lao_lv3 else 0) + (3 if su_lv3 else 0) + (2 if rank(bonds,"wang")>=3 else 0),
		"privateAllocationBonusPct": 8 if lin_lv3 else 0,
		"guActive": gu_lv3,
		"chenActive": chen_lv3,
		"laoActive": lao_lv3,
		"suActive": su_lv3,
		"linActive": lin_lv3,
	}


static func contextual_quote(char_id:String, ctx:Dictionary, talk_count:int) -> String:
	var tech := bool(ctx.get("hasTechOverweight",false))
	var risk := float(ctx.get("drawdownPct",0))
	var shorted:bool = ctx.get("shortWins",0)>0
	var rules := {
		"lao_chen":[tech and ctx.get("pathFlag")=="value",ctx.get("limitFill",false),risk>=8],
		"gu_yan":[ctx.get("guMarginCalled",false),shorted,tech],
		"su_he":[risk>=8 or ctx.get("mindsetState")=="tilted",risk<3 and ctx.get("mindsetState")=="focused",ctx.get("protected",false)],
		"wang":[ctx.get("avgTrust",0)>=85,risk>=5,ctx.get("fundActive",false)],
		"chen_xi":[ctx.get("liveBots",0)>0,shorted,ctx.get("backtest",false)],
		"zhou_heng":[tech,ctx.get("crossAsset",false),ctx.get("chapter",1)==4]
	}
	var index:int = clampi(ctx.chapter-1,0,3) if char_id=="lin_lan" and ctx.has("chapter") else rules.get(char_id,[]).find(true)
	if index>=0:
		return "bond.live.%s.%d"%[char_id,index]
	return "bond.quote.%s.%d"%[char_id,posmod(talk_count,3)]
