class_name SmaQuests
extends RefCounted

const MAIN_CHAPTERS := [
	["ch1_first_fill","ch1_apla_preview","ch1_desk_standing"],
	["ch2_sign_wang","ch2_deliver_mandate","ch2_build_studio"],
	["ch3_launch_fund","ch3_client_pledge","ch3_weather_shift"],
	["ch4_face_storm","ch4_survive_verdict","ch4_enter_finale"]
]
# Earliest chapter, session, required actions and destination.
const SIDE_QUESTS := {
	"sq_lao_chen":[1,3,1,"trade"], "sq_gu_yan":[1,4,1,"challenges"],
	"sq_su_he":[2,1,1,"trade"], "sq_wang":[2,1,1,"fund"],
	"sq_chen_xi":[2,11,2,"quant"], "sq_zhou_heng":[3,1,2,"macro"],
	"sq_lin_lan":[3,1,6,"statements"]
}
const FACTS := ["limitFill","protected","lowRiskDelivery","backtest","pairTrade","macroViewed","crossAsset","journal","shortWin"]


static func create_state() -> Dictionary:
	var sides := {}
	for id in SIDE_QUESTS:
		sides[id] = {"status":"locked","progress":0,"target":SIDE_QUESTS[id][2],"completedDay":-1}
	return {"currentChapter":1,"announcedChapters":[1],"claimedMainSteps":[],"sideQuests":sides,
		"endingReadiness":{},"facts":{},"reports":[],"unread":false}


static func normalize_state(raw:Variant) -> Dictionary:
	var q := create_state()
	if not raw is Dictionary:
		return q
	for key in ["claimedMainSteps","announcedChapters","reports"]:
		if not raw.get(key) is Array:
			continue
		for value in raw[key]:
			if key=="announcedChapters" and (value is float or value is int) and value==int(value):
				value = int(value)
			if value in q[key]:
				continue
			if key=="announcedChapters" and value in [1,2,3,4,5]:
				q[key].append(int(value))
			elif key=="reports" and value is String and value.length() in range(1,16) and q.reports.size()<500:
				q.reports.append(value)
			elif key=="claimedMainSteps" and MAIN_CHAPTERS.any(func(ch):return value in ch):
				q[key].append(value)
	if (raw.get("currentChapter") is int or raw.get("currentChapter") is float) and int(raw.currentChapter) in [1,2,3,4,5]:
		q.currentChapter = int(raw.currentChapter)
	if raw.get("facts") is Dictionary:
		for key in FACTS:
			if raw.facts.get(key) == true:
				q.facts[key] = true
	q.unread = raw.get("unread") == true
	if raw.get("sideQuests") is Dictionary:
		for id in SIDE_QUESTS:
			var old:Variant = raw.sideQuests.get(id)
			if not old is Dictionary or old.get("status") not in ["locked","available","completed"]:
				continue
			var row:Dictionary = q.sideQuests[id]
			row.status = old.status
			if old.get("progress") is float or old.get("progress") is int:
				row.progress = clampi(int(old.progress),0,row.target)
			if row.status=="completed":
				row.progress = row.target
				row.completedDay = maxi(0,int(float(str(old.get("completedDay",0)))))
	return q


static func is_valid(raw:Variant) -> bool:
	if not raw is Dictionary or not raw.get("sideQuests") is Dictionary:
		return false
	var normalized := normalize_state(raw)
	if not raw.get("announcedChapters") is Array or raw.announcedChapters.size()!=normalized.announcedChapters.size():
		return false
	for i in raw.announcedChapters.size():
		if raw.announcedChapters[i]!=normalized.announcedChapters[i]:
			return false
	if raw.sideQuests.size()!=SIDE_QUESTS.size():
		return false
	for id in SIDE_QUESTS:
		if not raw.sideQuests.get(id) is Dictionary:
			return false
		for field in normalized.sideQuests[id]:
			if raw.sideQuests[id].get(field)!=normalized.sideQuests[id][field]:
				return false
	for key in ["currentChapter","claimedMainSteps","facts","reports"]:
		if raw.get(key) != normalized[key]:
			return false
	return true


static func ending_compass(s:Dictionary) -> Dictionary:
	return {
		"fiduciaryTrust":clampi(maxi(int(s.get("avgTrust",0)),int(s.get("mandatesDone",0))*25),0,100),
		"alphaScale":clampi(int(s.get("careerRank",1))*10+int(s.get("fundReturnPct",0))*2,0,100),
		"quantDepth":mini(100,int(s.get("liveBots",0))*40+int(s.get("backtest",false))*20+15*int(s.get("fundLinked",false))),
		"discipline":clampi(100-int(float(s.get("maxDrawdownPct",0))*5),0,100),
		"nearest":SmaEndgame.evaluate_ending(s).id
	}


static func evaluate(raw:Dictionary,s:Dictionary) -> Dictionary:
	var q := normalize_state(raw)
	var day := int(s.get("day",0))
	var rank := int(s.get("careerRank",1))
	var trades := int(s.get("tradeCount",0))
	var done := int(s.get("mandatesDone",0))
	var funded := bool(s.get("fundActive",false))
	var crisis := bool(s.get("blackFridayDone",false))
	var solo:bool = not funded and (s.get("u32",false) or (day>=50 and rank>=5))
	var seen:Dictionary = s.get("seen",{})
	var graduated := bool(s.get("graduated",false)) or seen.has("epilogue")
	var tests := [
		[trades>=1 and (s.get("receipt",false) or day>=1),day>=SmaEarnings.OPENING_PREVIEW_DAY,
			trades>=3 or s.get("unitsDone",0)>=4 or s.get("licensesCount",0)>0],
		[s.get("mandateActive",false) or done>0 or funded,done>0 or funded,
			s.get("studioStaffCount",0)>0 or rank>=4 or funded],
		[funded or (rank>=5 and day>=30 and trades>=25),seen.has("client_trust") or (not funded and (day>=35 or s.get("challengeDone",false))),
			seen.has("rival_margin_call") or seen.has("crisis_eve") or (day>=35 and s.get("protected",false))],
		[seen.has("black_friday") or crisis or solo,crisis or solo,graduated]
	]
	# A later irreversible milestone supersedes missing early receipts in migrated careers.
	var floor_chapter := 5 if graduated else (4 if crisis or seen.has("black_friday") or solo else 1)
	if funded or (rank>=5 and day>=30 and trades>=25):
		floor_chapter = maxi(floor_chapter,3)
	elif done>0 or s.get("mandateActive",false) or seen.has("ch1_wang_enters"):
		floor_chapter = maxi(floor_chapter,2)
	var prior:int = q.currentChapter
	var steps := []
	for i in 4:
		if i+1>q.currentChapter:
			break
		var complete := true
		for j in 3:
			var key:String = MAIN_CHAPTERS[i][j]
			if key in q.claimedMainSteps:
				continue
			if tests[i][j] or i+1<floor_chapter:
				q.claimedMainSteps.append(key)
				if tests[i][j]:
					steps.append(key)
			else:
				complete = false
		if complete:
			q.currentChapter = maxi(q.currentChapter,i+2)
	var progress := {
		"sq_lao_chen":int(s.get("limitFill",false)),
		"sq_gu_yan":int(s.get("duelsDone",0)>0),
		"sq_su_he":int(s.get("protected",false)),
		"sq_wang":int(s.get("lowRiskDelivery",false) or (funded and s.get("avgTrust",0)>=85)),
		"sq_chen_xi":int(s.get("backtest",false))+int(s.get("liveBots",0)>0 or s.get("pairTrade",false)),
		"sq_zhou_heng":int(s.get("macroViewed",false))+int(s.get("crossAsset",false) or s.get("cyclical",false)),
		"sq_lin_lan":mini(5,s.get("reportsCount",0))+int(s.get("journal",false))
	}
	var completed := []
	var count := 0
	for id in SIDE_QUESTS:
		var row:Dictionary = q.sideQuests[id]
		if row.status=="completed":
			count += 1
			continue
		if q.currentChapter<SIDE_QUESTS[id][0] or day+1<SIDE_QUESTS[id][1] or (id=="sq_lin_lan" and count<2):
			continue
		if row.status=="locked":
			q.unread = true
		row.status = "available"
		row.progress = maxi(row.progress,progress[id])
		if row.progress>=row.target:
			row.status = "completed"
			row.completedDay = day
			q.unread = true
			count += 1
			completed.append(id)
	q.endingReadiness = ending_compass(s)
	return {"state":q,"changed":raw!=q,"newSteps":steps,"completedSideQuests":completed,
		"chapterAdvancedTo":q.currentChapter if q.currentChapter>prior else 0,
		"chapterSummary":{"chapter":q.currentChapter,"claimed":q.claimedMainSteps.size()},"endingCompass":q.endingReadiness}
