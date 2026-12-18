class_name SmaProtagonist
extends RefCounted

const ORIGINS := ["career_switcher", "finance_grad", "broker_clerk"]
const FILMS := ["opening_prologue", "black_friday_storm", "ending_iron_guardian",
	"ending_legend_titan", "ending_quant_architect", "ending_boutique_master",
	"ending_crisis_survivor", "ending_leverage_echo"]


const MAIN_CGS := [
	{"id":"main_wang_mandate", "storyId":"ch1_wang_enters", "chapter":1},
	{"id":"main_gu_margin_call", "storyId":"rival_margin_call", "chapter":2},
	{"id":"main_old_ledger", "storyId":"ch3_protagonist_past", "chapter":3},
	{"id":"main_graduation_hearing", "storyId":"ch4_aftermath_verdict", "chapter":4},
]

const SEASON2_CGS := [
	{"id":"s2_rival_challenge", "storyId":"s2_rival_fund_launch", "act":1},
	{"id":"s2_sovereign_summit", "storyId":"s2_apex_summit", "act":3},
]


static func main_cg(id: String) -> String:
	return "res://assets/cg/%s.png" % id


static func season2_cg(id: String) -> String:
	return "res://assets/cg/%s.png" % id


static func season2_still(story: String) -> String:
	for spec in SEASON2_CGS:
		if spec.storyId == story:
			return spec.id
	return ""


static func main_still(story: String) -> String:
	if story in ["graduation", "graduation_unfunded"]:
		return "main_graduation_hearing"
	if story == "wang_letter":
		return "main_wang_mandate"
	for spec in MAIN_CGS:
		if spec.storyId == story:
			return spec.id
	return ""


static func character_cg(id: String) -> String:
	return "res://assets/cg/char_%s.png" % id


static func origin_ids() -> Array:
	return ORIGINS.duplicate()


static func origin_def(id: String) -> Dictionary:
	var key: String = id if id in ORIGINS else ORIGINS[0]
	return {"id": key, "titleKey": "protagonist.origin." + key + ".title",
		"descKey": "protagonist.origin." + key + ".desc"}


static func create_state(origin_id := "career_switcher") -> Dictionary:
	return {"originId": origin_def(origin_id).id, "noteStage": 1, "cutscenesSeen": []}


static func films(raw: Variant) -> Array:
	var result := []
	if raw is Array:
		for id in raw:
			if id is String and id in FILMS and id not in result:
				result.append(id)
	return result


static func normalize_state(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return create_state()
	var state := create_state(str(raw.get("originId", "")))
	var stage: Variant = raw.get("noteStage")
	if stage is float or stage is int:
		state.noteStage = clampi(int(stage), 1, 4)
	state.cutscenesSeen = films(raw.get("cutscenesSeen"))
	return state


static func is_valid(raw: Variant) -> bool:
	return raw is Dictionary and raw.get("originId") in ORIGINS and raw.get("noteStage") in [1,2,3,4] \
		and raw.get("cutscenesSeen") is Array and films(raw.cutscenesSeen) == raw.cutscenesSeen


static func origin_traits(origin_id: String) -> Dictionary:
	var traits := {"recoveryMult":1.0,"reviewXpMult":1.0,"lossIntensityMult":1.0,
		"cooldownReduction":0,"academyXpMult":1.0,"researchHints":false,
		"commissionMult":1.0,"trustBonus":0,"depth":false}
	match origin_id:
		"broker_clerk":
			traits.merge({"commissionMult":0.8,"trustBonus":5,"depth":true},true)
		"finance_grad":
			traits.merge({"cooldownReduction":1,"academyXpMult":1.15,"researchHints":true},true)
		_:
			traits.merge({"recoveryMult":1.25,"reviewXpMult":1.20,"lossIntensityMult":0.85},true)
	return traits
