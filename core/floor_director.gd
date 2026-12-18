class_name SmaFloorDirector
extends RefCounted

# Seat, hair, jacket, tie. Order is the normal left-to-right seating plan.
const CAST := {
	"protagonist":["04","#111c33","#f8fafc","#14b8a6"],
	"wang":["lounge","#737887","#865744","#eac099"],
	"lao_chen":["tea","#adb6bf","#788653","#cfdb97"],
	"su_he":["risk","#203046","#176267","#5de6cf"],
	"lin_lan":["lead","#784431","#344a6a","#ebbc86"],
	"gu_yan":["momentum","#663527","#faf5ed","#dc3744"],
	"zhou_heng":["macro","#484654","#bc834c","#744432"],
	"chen_xi":["server","#182843","#598cc5","#9af1ff"],
}
const SKITS := {
	"win":["gu_yan","lin_lan"], "stop":["su_he","protagonist"],
	"loss":["lao_chen","protagonist"], "lead":["gu_yan","chen_xi"],
	"margin":["gu_yan","lao_chen"], "bot":["chen_xi","protagonist"],
	"crash":["su_he","zhou_heng"], "rally":["gu_yan","lao_chen"],
	"steady":["wang","lin_lan"], "panic":["wang","su_he"],
	"macro":["zhou_heng","chen_xi"], "eve":["lin_lan","su_he"],
	"clear":["lin_lan","wang"], "bell":["protagonist","lin_lan"],
}


static func react_to_event(event: Dictionary, ctx: Dictionary) -> Dictionary:
	var pnl := float(event.get("realized", event.get("pnl",0)))
	var equity := maxf(1,ctx.get("equity",1))
	var cue := ""
	var poses := {}
	if event.get("kind") == "quant_bot_filled":
		poses.chen_xi = ["cheer","coin"] if pnl > 0 else ["inspect","alpha"]
		poses.quant_rack = ["alert","alpha"]
		if pnl > 0:
			cue = "bot"
	elif pnl > 0:
		var big: bool = pnl >= 500 or pnl >= equity*0.05 or event.get("returnPct",0) >= 5
		poses.protagonist = ["cheer","star" if big else "coin"]
		poses.lin_lan = ["inspect","star" if big else "heart"]
		if ctx.get("overtook",false):
			poses.gu_yan = ["sweat","sweat"]
		if big:
			cue = "win"
	elif pnl < 0 or event.get("stopTriggered",false):
		if event.get("stopTriggered",false) or (-pnl < equity*0.03 and ctx.get("mood") != "tilted"):
			poses.protagonist = ["inspect","shield"]
			poses.su_he = ["inspect","shield"]
			cue = "stop"
		else:
			poses.protagonist = ["sweat","cloud"]
			poses.lao_chen = ["sip_tea","tea"]
			cue = "loss"
	else:
		poses.protagonist = ["typing","none"]
		if ctx.get("weight",0)>30:
			poses.su_he = ["alert","warning"]
	if event.get("book") in ["mandate","fund"]:
		poses.su_he = ["inspect","shield"]
		if event.book == "mandate":
			poses.wang = ["sweat","sweat"] if pnl<0 else ["inspect","heart"]
	return {"poses":poses,"cue":cue,"pnl":pnl,"event":event,"duration":5.5}


# Enumerate accepted save values so old or unknown flags cannot become raw translation keys.
const CHOICE_MEMORIES := {
	"lin_lan": {"bond_linlan_path": ["flagship_titan", "boutique_steward"]},
	"gu_yan": {"bond_gu_path": ["vol_scaled", "sharpe_duel"], "rival_stance": ["steady", "selective"]},
	"chen_xi": {"bond_chen_path": ["oos_friction", "regime_slice"]},
	"lao_chen": {"bond_laochen_path": ["tranche_coverage", "margin_of_safety"]},
	"su_he": {"bond_suhe_path": ["cash_buffer", "lp_transparency"]},
	"zhou_heng": {"zhou_lesson": ["buffer", "cycle"]},
	"wang": {"wang_bond_vow": ["open_books", "steady_hand"], "wang_followup": ["referred", "disclosed"]},
}


static func _memory_key(id: String, flags: Dictionary) -> String:
	var options: Dictionary = CHOICE_MEMORIES.get(id, {})
	for key in options:
		if flags.get(key) in options[key]:
			return "floor.memory.%s.%s" % [key, flags[key]]
	return ""


static func actor_dialogue(id: String, ctx: Dictionary) -> String:
	var era := str(ctx.get("presetId","standard"))
	var era_key := "floor.era.%s.%s" % [id, era]
	var flags: Dictionary = ctx.get("flags",{})
	var row: Dictionary = ctx.get("rivals",{}).get(id,{})
	if ctx.get("celebrate",false):
		return "floor.line.clear"
	if ctx.get("storm",false) and id in ["su_he","wang","lin_lan"]:
		return "floor.line.eve"
	# Urgent desk events always take precedence over a personal recollection.
	var memory := _memory_key(id, flags)
	var urgent: bool = (id == "gu_yan" and (ctx.get("margin", false) or ctx.get("lead", false))) \
		or (id == "wang" and ctx.get("panic", false)) or (id == "su_he" and ctx.get("risk", false)) \
		or (id == "zhou_heng" and ctx.get("macroDay", false)) or ctx.get("storm", false)
	if not memory.is_empty() and not urgent and int(ctx.get("day", 0)) % 2 == 0:
		return memory
	match id:
		"gu_yan":
			if ctx.get("margin",false): return "floor.line.margin"
			if ctx.get("lead",false): return "floor.line.lead"
			if era in ["whipsaw","bootstrap"]: return era_key
			if flags.has("rival_stance"): return "floor.line.challenge"
		"wang":
			if ctx.get("panic",false): return "floor.line.panic"
			if flags.get("client_trust")=="high": return "floor.line.trust"
		"su_he":
			if ctx.get("risk",false): return "floor.line.risk"
			if era in ["iron_fiduciary","crisis_gauntlet"]: return era_key
			if flags.get("risk_response") in ["cut","hedge"]: return "floor.line.hedge"
		"zhou_heng":
			if ctx.get("macroDay",false): return "floor.line.macro"
			if era in ["high_rates","crisis_gauntlet"] and not ctx.get("storm",false): return era_key
		"lao_chen":
			if ctx.get("index",0)<=-1.2: return "floor.line.tea"
		"chen_xi":
			if ctx.get("bots",0)>0: return "floor.line.server"
		"lin_lan":
			var pid := String(ctx.get("presetId","standard"))
			if pid != "standard" and int(ctx.get("day",0)) <= 2:
				return "floor.line.preset." + pid
	return row.get("quoteKey",ctx.get("bonds",{}).get(id,{}).get("quoteKey","floor.line.bell"))


static func direct(ctx: Dictionary, reaction := {}) -> Dictionary:
	var day := int(ctx.get("day",0))
	var chapter := int(ctx.get("chapter",1))
	var rivals: Dictionary = ctx.get("rivals",{})
	var gu: Dictionary = rivals.get("gu_yan",{})
	var gap := float(gu.get("returnPct",0))-float(rivals.get("player",{}).get("returnPct",0))
	var since := day-int(gu.get("marginCallDay",day))
	var c := ctx.duplicate()
	c.margin = ctx.get("reflecting",false) or (gu.get("marginCalled",false) and since>=0 and since<5)
	c.lead = not c.margin and (gu.get("todayPct",0)>=2.5 or gap>=4)
	c.storm = (chapter>=4 or ctx.get("eve",false)) and not ctx.get("complete",false)
	c.panic = ctx.get("redemption",false) or ctx.get("mandateDD",0)>=SmaFastForward.MANDATE_WARNING_PCT
	c.risk = c.storm or c.panic or ctx.get("weight",0)>25 or ctx.get("cash",100)<15 or ctx.get("call",false) or ctx.get("fundDD",0)>=8
	c.actors = {}
	for id in CAST:
		var bond: Dictionary = ctx.get("bonds",{}).get(id,{})
		var ready: bool = bond.get("storyUnlocked",false) and not bond.get("storyDone",false)
		var active: bool = ctx.get("side",{}).get("sq_"+id,{}).get("status","locked")=="available"
		if id=="zhou_heng" and not (chapter>=2 or ctx.get("macroDay",false) or active or ready): continue
		if id=="wang" and not (ctx.get("client",false) or c.panic or chapter>=4 or c.storm or ready or active): continue
		if id=="su_he" and day<1 and not c.risk and not reaction.get("poses",{}).has(id): continue
		var pose := ["idle","none"]
		var badge := "none"
		if active or bond.get("talkCooldown",1)==0: badge="bond_star"
		if ready or ctx.get("cueActor","")==id: badge="story_bang"
		var row: Dictionary = rivals.get(id,{})
		match id:
			"protagonist":
				pose = ["typing","none"]
				if ctx.get("ath",false): pose=["cheer","star"]
				elif ctx.get("mood")=="tilted": pose=["tilt","steam_red"]
				elif ctx.get("mood")=="euphoric": pose=["cheer","coin"]
				elif rivals.get("player",{}).get("todayPct",0)<-1: pose=["sweat","sweat"]
			"gu_yan":
				if c.margin: pose=["slump","cloud"]
				elif row.get("todayPct",0)<=-2.5: pose=["sweat","steam_red"]
				elif c.lead: pose=["brag","coin"]
				elif row.get("rank")==1 or ctx.get("duel",false): pose=["brag","star"]
			"chen_xi":
				if row.get("todayPct",0)>=1.5 or row.get("rank")==1: pose=["inspect","alpha"]
				elif ctx.get("bots",0)>0: pose=["typing","alpha"]
			"lao_chen":
				if ctx.get("index",0)<=-1.2 or ctx.get("discipline",false): pose=["sip_tea","tea"]
			"su_he":
				if c.risk:
					pose=["alert","warning"]
					badge="risk_warn"
			"lin_lan":
				pose=["inspect","star" if ctx.get("trophy",false) else "none"]
				if c.storm: pose=["alert","shield"]
			"wang":
				if c.panic or c.storm:
					pose=["sweat","sweat"]
					badge="risk_warn"
				elif ctx.get("mandateReturn",0)>0: pose=["cheer","heart"]
			"zhou_heng":
				if ctx.get("macroDay",false): pose=["inspect","alpha"]
		pose = reaction.get("poses",{}).get(id,pose)
		if ctx.get("celebrate",false): pose=["celebrate","star"]
		c.actors[id] = {"id":id,"seat":CAST[id][0],"pose":pose[0],"emote":pose[1],"badge":badge,
			"dialogue":actor_dialogue(id,c),"stats":row,"bond":bond,"ready":ready}
	c.staff = {}
	for role in ctx.get("staff",[]):
		c.staff[role] = "skill_bolt" if role in ctx.get("skills",[]) else "none"
	c.rack = ctx.get("bots",0)>0 or ctx.get("unlocked",false)
	return c


static func select_micro_skit(c: Dictionary, shown: Array, cue := "") -> Dictionary:
	var triggers := { "clear":c.get("celebrate",false),"eve":c.get("storm",false),
		"margin":c.get("margin",false),"panic":c.get("panic",false),
		"crash":c.get("index",0)<=-1.5 or c.get("bear",false),"macro":c.get("macroDay",false),
		"lead":c.get("lead",false),"rally":c.get("index",0)>=1.5,
		"steady":c.get("mandateReturn",0)>0,"bell":true }
	var ids := [cue] if cue!="" else triggers.keys()
	for id in ids:
		if not SKITS.has(id) or id in shown or not triggers.get(id,true): continue
		var beats := []
		for i in 2:
			beats.append({"id":SKITS[id][i],"key":"floor.skit.%s.%d"%[id,i]})
		return {"id":id,"beats":beats}
	return {}


# Only one visitor can occupy the aisle. A local clock keeps walks independent
# of simulation speed, order processing and the exchange's random stream.
static func active_stroll(ctx: Dictionary, clock_sec: float) -> Dictionary:
	if ctx.get("reducedMotion",false) or clock_sec < 0: return {}
	var slot := int(clock_sec / 12.0) % 4
	var id: String = ["lin_lan","gu_yan","wang","lao_chen"][slot]
	if ctx.has("actors") and not ctx.actors.has(id): return {}
	var hot: bool = ctx.get("rivals",{}).get("gu_yan",{}).get("todayPct",0) >= 2.0
	if id == "gu_yan" and (ctx.get("margin",false) or not (hot or ctx.get("lead",false))): return {}
	if id == "wang" and not (ctx.get("actors",{}).has(id) or ctx.get("client",false)): return {}
	if id == "lao_chen" and absf(ctx.get("index",0)) < 1.2: return {}
	var elapsed := fmod(clock_sec,12.0)
	var panic: bool = id == "wang" and ctx.get("panic",false)
	var duration := 2.5 if panic else 4.0
	var hold := 3.5
	if elapsed >= duration*2+hold: return {}
	var progress := clampf(minf(elapsed,duration*2+hold-elapsed)/duration,0,1)
	var visiting := progress >= 1.0
	var pace := 0.0
	if visiting and (id == "gu_yan" or panic):
		pace = sin(TAU*(elapsed-duration)/hold*(3 if panic else 1))*7
	return {"id":id, "progress":progress, "visiting":visiting, "pace":pace,
		"walk_step":int(elapsed*5.0)%2 if not visiting or pace!=0 else 0,
		"emote":["check","coin","sweat" if panic else "tea","tea"][slot]}


static func overhead_tags(ctx: Dictionary, reaction := {}) -> Dictionary:
	var tags := {}
	for id in ["gu_yan","chen_xi","lao_chen"]:
		var pct := float(ctx.get("rivals",{}).get(id,{}).get("todayPct",0))
		if id=="gu_yan" and ctx.get("margin",false):
			tags[id] = {"key":"call","value":"","color":"#ff8684"}
		elif id=="chen_xi" and reaction.get("cue","")=="bot":
			tags[id] = {"key":"bot","value":SmaFormat.compact(reaction.pnl),"color":"#74ecff"}
		elif id=="lao_chen" and ctx.get("index",0)<=-1.2:
			tags[id] = {"key":"tea","value":"","color":"#87f1b3"}
		elif absf(pct)>=1.5:
			var key := "alpha" if id=="chen_xi" else ("rally" if id=="gu_yan" and pct>0 else "move")
			tags[id] = {"key":key,"value":SmaFormat.pct(pct,1),"color":"#75efff" if id=="chen_xi" else ("#ffda74" if pct>0 else "#ff9191")}
	return tags
