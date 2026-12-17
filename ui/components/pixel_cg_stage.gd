class_name SmaPixelCgStage
extends Control

const SUPPORTED_SCENES := ["exam_desk", "exam_passed", "morning_commute", "floor_entrance", "chapter_card",
	"storm_crash","ending_beacon","ending_titan","ending_quant","ending_freedom",
	"ending_dawn_after_rain","ending_dark_floor"]
const CHAPTER_PLATES := ["morning_commute", "exam_desk", "floor_entrance", "storm_crash", "ending_iron_guardian"]
const INK := Color("#0a1025")
const BLUE := Color("#233658")
const GOLD := Color("#ffc469")
const ICE := Color("#91e9ff")
const TEAL := Color("#56f2bc")
const RED := Color("#ff6356")
const BAYER := [0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5]
var shot := {}
var elapsed := 0.0
var plate: Texture2D
var canvas := Control.new()
var frame := TextureRect.new()
var frozen := false


func _ready() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(320,180)
	vp.disable_3d = true
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(vp)
	canvas.size = Vector2(320,180)
	vp.add_child(canvas)
	canvas.draw.connect(paint)
	frame.texture = vp.get_texture()
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.texture_filter = TEXTURE_FILTER_NEAREST
	frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(frame)
	frame.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func present(data: Dictionary) -> void:
	shot = data
	var path := str(shot.get("image", ""))
	if shot.get("scene") == "chapter_card":
		path = "res://assets/cg/%s.png" % CHAPTER_PLATES[shot.chapter - 1]
	plate = load(path) if path.begins_with("res://assets/cg/") and ResourceLoader.exists(path) else null
	frozen = get_node("/root/Game").settings.get("reducedMotion", false)
	elapsed = 3.0 if frozen else 0.0
	canvas.queue_redraw()


func _process(delta: float) -> void:
	if frozen or not is_visible_in_tree():
		return
	var before := int(elapsed * 18)
	elapsed += delta
	if before != int(elapsed * 18):
		canvas.queue_redraw()


func r(x:int,y:int,w:int,h:int,c:Color) -> void:
	canvas.draw_rect(Rect2i(x,y,w,h),c)


func line(x:int,y:int,u:int,v:int,c:Color) -> void:
	canvas.draw_line(Vector2(x,y),Vector2(u,v),c,1)


func label(x:int,y:int,s:String,c:Color,limit:=320) -> void:
	canvas.draw_string(SmaUiTheme.pixel_font_10(),Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,limit,10,c)


func sky(a:Color,b:Color) -> void:
	for y in 150:
		var t := y / 15.0
		var c := a.lerp(b,floorf(t)/10)
		r(0,y,320,1,c)
		for x in 4:
			if BAYER[(y%4)*4+x] < fmod(t,1)*16:
				var alt := a.lerp(b,ceilf(t)/10)
				for px in range(x,320,4):
					r(px,y,1,1,alt)


func city(dawn:=false, travel:=false) -> void:
	sky(Color("#594780") if dawn else Color("#11183d"),Color("#ffb96e") if dawn else Color("#7261a4"))
	if dawn:
		for j in range(30,0,-1):
			canvas.draw_circle(Vector2(95,76),j,Color(1,0.7,0.3,0.04))
		canvas.draw_circle(Vector2(95,76),16,Color("#fff2af"))
	for layer in 2:
		for i in range(-1,24):
			var x := i*17 - (int(elapsed*(4+layer*9))%17 if travel else 0)
			var y := 61 + posmod(i*37+layer*33,53) + layer*22
			var c := Color("#594577") if layer == 0 else BLUE
			r(x,y,16,145-y,c)
			r(x+4,y-4,8,4,c)
			line(x+6,y-11,x+6,y,c)
			for k in range(y+3,138,5):
				for j in 3:
					if posmod(k*7+i*11+j*5,9) < 4:
						r(x+2+j*5,k,2,2,GOLD if (i+k)%3 else ICE)
	for x in [0,72,230,315]:
		r(x,0,5,144,INK)
		r(x+5,0,1,144,BLUE)
	r(0,136,320,44,INK)


func rain() -> void:
	for i in 134:
		var y := int(i*47+elapsed*125)%137
		var x := posmod(i*131-int(y*0.45),320)
		line(x,y,x-3,y+6,Color(0.6,0.84,1,0.49))


func person(x:int,y:int,hair:Color,long_hair:=false) -> void:
	for j in 50:
		var w := mini(31,11+j*2)
		r(x-w,y+j,w*2,1,INK)
		r(x-w+1,y+j,3,1,BLUE)
		r(x+w-2,y+j,2,1,Color("#605677"))
	r(x-9,y-15,18,16,Color("#be7259"))
	line(x-12,y,x,y+11,ICE)
	line(x+12,y,x,y+11,ICE)
	for j in (53 if long_hair else 31):
		var w := 9+mini(j,8)-maxi(0,j-23)/2 if j<31 else 17
		r(x-w,y-37+j,w*2,1,hair)
		r(x-w,y-37+j,2,1,Color("#966476"))
	for j in 9:
		line(x-15+3*j,y-28+j%3,x-11+3*j,y-32+j%4,BLUE.lightened(0.18))
		line(x-14+j*3,y-11,x-16+j*3,y-5+j%3,hair)


func monitor(x:int,y:int,w:int,h:int,down:=false) -> void:
	r(x+w/2-3,y+h,6,6,BLUE)
	r(x,y,w,h,INK)
	r(x+2,y+2,w-4,h-4,Color("#14304d"))
	for j in range(6,h-3,6):
		r(x+3,y+j,w-6,1,BLUE)
	for j in range(4,w-5,4):
		var v := j/float(w)
		var p := y+int(h*(0.24+0.51*(v if down else 1-v)))+int(sin(j+elapsed)*2)
		var c := RED if (j%12 != 0)==down else TEAL
		r(x+j,p-3,1,7,c)
		r(x+j-1,p-1,3,3,c)


func cup(x:int,y:int) -> void:
	r(x+15,y+3,8,10,GOLD)
	r(x+17,y+5,4,6,INK)
	r(x,y,17,16,Color("#ffe6ae"))
	r(x+12,y,5,16,Color("#cb865f"))
	r(x+1,y,15,2,Color("#512940"))
	for j in 16:
		var v := int(j+elapsed*11)%22
		r(x+7+int(sin(v*0.4+elapsed)*2),y-2-v,2,1,Color(1,1,1,0.5-v/50.0))


func desk() -> void:
	r(0,118,320,62,Color("#743c42"))
	for i in 21:
		r(i*47%295,119+i*13%60,20,1,Color("#a65b49"))
	for i in 6:
		var x := 8+i*11%13
		r(x,125-i*7,56,7,INK)
		r(x+1,126-i*7,53,5,[RED,BLUE,Color("#bd8349")][i%3])
		r(x+9,126-i*7,18,2,GOLD)
	r(86,62,4,62,INK)
	line(88,63,129,42,INK)
	line(88,64,129,43,GOLD)
	for j in 94:
		var w := 10+int(j*0.76)
		r(128-w,52+j,2*w,1,Color(1,0.68,0.19,0.27+sin(elapsed*3)*0.025))
	for j in 18:
		r(118-j,38+j,20+2*j,1,Color("#17243c"))
	r(102,55,53,3,Color("#fff798"))
	for x in [60,119,181]:
		r(x,130,56,34,Color("#ffd18f"))
		for j in 6:
			r(x+5,134+j*4,27+j%3*6,1,Color("#ae6b4e"))
		line(x+38,147,x+48,157,RED)
		line(x+48,147,x+38,157,RED)
	r(46,152,48,20,Color("#f6cb98"))
	r(77,158,11,10,RED)
	r(79,160,7,6,Color("#f6cb98"))
	cup(262,123)
	person(210,122,INK)
	r(163,146,94,34,INK)
	r(166,148,88,3,BLUE)


func paint() -> void:
	if shot.is_empty():
		return
	var scene: String = shot.scene
	var z := 1.0 if frozen else 1.0+minf(0.06,elapsed*0.012)
	var offset := (Vector2(160,90)*(1-z)).round()
	if scene == "exam_passed" and absf(elapsed-1.2)<0.13:
		offset.y += int(sin(elapsed*95)*2)
	canvas.draw_set_transform(offset,0,Vector2.ONE*z)
	r(0,0,320,180,INK)
	if plate:
		_paint_plate()
		return
	elif scene == "storm_crash" or scene.begins_with("ending_"):
		finale(scene)
	elif scene == "exam_desk":
		city()
		rain()
		desk()
	elif scene == "exam_passed":
		r(31,14,258,152,BLUE)
		r(36,20,248,133,Color("#788ca5"))
		r(42,25,236,122,INK)
		r(48,31,224,108,Color("#10304a"))
		for j in range(31,139,3):
			r(48,j,224,1,Color("#133756"))
		label(62,51,get_node("/root/I18n").t("cg.exam"),ICE)
		r(62,57,193,1,ICE)
		label(62,74,"DESK-04   /   "+get_node("/root/Game").display_player_name(),Color.WHITE,193)
		label(62,89,"MON   08:45",GOLD)
		r(62,118,190,5,BLUE)
		r(62,118,int(190*minf(1,0.6+elapsed/3)),5,TEAL)
		if elapsed>1:
			var h := mini(86,int((elapsed-1)*430))
			r(161,h-15,90,36,TEAL)
			r(163,h-13,86,32,INK)
			label(173,h+1,"PASSED",Color.WHITE)
			label(192,h+13,get_node("/root/I18n").t("cg.pass"),TEAL)
			for i in 16:
				var a := minf(1,elapsed-1)
				r(205+int(cos(i)*a*71),h+int(sin(i)*a*32),2,2,GOLD)
		r(250,156,8,2,TEAL)
	elif scene == "morning_commute":
		city(true,true)
		tower()
		for j in 2:
			var x := posmod(340*j-int(elapsed*72),680)-340
			r(x,108,339,44,Color("#ffc992"))
			r(x,110,339,4,RED)
			for i in 14:
				r(x+i*24+4,118,18,17,BLUE)
				r(x+i*24+5,119,16,3,ICE)
			r(x,140,339,6,RED)
		for x in range(0,320,32):
			r(x,148,4,32,INK)
		r(0,155,320,3,BLUE)
	elif scene == "floor_entrance":
		city(true)
		r(0,20,320,18,INK)
		for j in 3:
			var x := j*246-int(elapsed*35)%246
			label(x,33,"NVDO +2.4%",TEAL)
			label(x+82,33,"APLA -0.6%",RED)
			label(x+164,33,"MKT +0.4%",TEAL)
		for row in 3:
			for j in 8:
				monitor(j*43-7,78+row*29,42,24,j%3==1)
		person(98,145,BLUE)
		person(155,131,Color("#241c37"),true)
		person(220,139,INK,true)
		var gap := mini(160,int(elapsed*88))
		for x in [-gap,160+gap]:
			r(x,0,160,180,BLUE)
			r(x+2,0,156,180,Color("#587390"))
			r(x+6,0,3,180,ICE)
	elif scene == "chapter_card":
		chapter(shot.chapter)
	r(0,8,320,1,BLUE)
	r(0,171,320,1,BLUE)
	r(0,0,320,8,INK)
	r(0,172,320,8,INK)


func tower() -> void:
	r(194,26,53,117,INK)
	r(202,19,34,7,BLUE)
	for i in range(30,127,5):
		r(197,i,45,3,Color("#457199"))
		r(198,i,4,3,GOLD)
		r(227,i,7,3,ICE)
	r(195,34,50,15,INK)
	label(199,45,"FARVIEW",GOLD)


func chapter(n:int) -> void:
	city(n in [1,2,5])
	if n==3:
		tower()
	if n==4:
		rain()
		monitor(181,44,119,80,true)
	if n==2:
		cup(231,126)
	if n in [1,2]:
		r(189,132,38,22,GOLD)
		r(192,135,10,16,BLUE)
		r(206,139,18,2,INK)
		r(206,144,15,2,INK)
	if n==5:
		r(0,109,320,61,Color("#466495"))
		for i in 70:
			r((i*73+int(elapsed*3))%320,110+i*13%50,6,1,GOLD)
	_chapter_title(n)


func _chapter_title(n: int) -> void:
	var c:Color = [ICE,GOLD,TEAL,RED,GOLD][n-1]
	r(19,51,160,70,Color("#0d162aee"))
	r(19,51,2,70,c)
	label(33,73,"F A R V I E W    /    0"+str(n),c)
	label(33,91,get_node("/root/I18n").t("cg.ch"+str(n)),Color.WHITE)
	label(33,108,get_node("/root/I18n").t("cg.sub"+str(n)),c)


func waterfront(dusk:bool) -> void:
	sky(Color("#5b427f") if dusk else Color("#4d83bb"), Color("#ffd18a"))
	canvas.draw_circle(Vector2(176,76),23,Color("#ffdfa2"))
	for i in 12:
		var x := posmod(i*73+int(elapsed*2),362)-30
		var y := 13+i*29%52
		r(x,y,17+i%5*6,3,Color(1.0,0.83,0.7,0.42))
		r(x+10,y-3,12+i%4*6,4,Color(1.0,0.83,0.7,0.45))
	for j in 64:
		var ocean := Color("#90547d") if dusk else Color("#4591ac")
		r(0,93+j,320,1,ocean.lerp(BLUE,j/82.0))
		var dx := int(sin(elapsed*2+j*7)*13)
		r(167+dx-j%13,93+j,5+j%11,1,Color("#ffce84"))
		for i in 3:
			r(posmod(i*103+j*37+dx,320),93+j,4+j%8,1,Color(1,0.85,0.75,0.36))
	var bx := 202+int(elapsed*3)%65
	for j in 20:
		r(bx-j/2,87+j,j/2+1,1,Color("#fff0bb"))
	r(bx-12,108,22,3,BLUE)
	for x in [0,53,268,315]:
		r(x,0,5,152,INK)
	r(0,130,320,50,Color("#613443") if dusk else BLUE)
	r(0,131,320,4,GOLD if dusk else ICE)


func phone(dark:bool) -> void:
	var x := 232+(0 if dark else int(sin(elapsed*53)*2))
	r(x-6,162,64,6,Color("#050713"))
	r(x,139,55,24,Color("#261a33") if dark else Color("#95293e"))
	for i in 4:
		for j in 3:
			r(x+13+j*8,144+i*4,6,2,BLUE if dark else Color("#ffad85"))
	r(x-3,132,62,9,INK if dark else RED)
	for dx in [-3,47]:
		r(x+dx,137,12,8,INK if dark else RED)
	var glow := 1.0 if frozen else 0.55+0.45*sin(elapsed*(3 if dark else 12))
	canvas.draw_circle(Vector2(x+44,149),9,Color(1,0.05,0.12,0.22*glow))
	r(x+42,147,5,4,RED*glow)


func finale(scene:String) -> void:
	match scene:
		"storm_crash":
			city()
			rain()
			var bolt := fmod(elapsed,4.5)
			if frozen or (bolt>0.55 and bolt<0.85):
				line(278,0,252,33,ICE)
				line(252,33,266,29,ICE)
				line(266,29,239,65,Color.WHITE)
				r(0,0,320,128,Color(0.75,0.78,1.0,0.13))
			for i in 3:
				monitor(13+98*i,39,96,76,true)
			r(101,52,118,39,Color("#591832"))
			label(137,76,"-18.4%",Color.WHITE)
			r(0,125,320,55,Color("#3b1730"))
			for i in 38:
				r(i*73%310,126+i*11%52,6,1,Color("#72233c"))
			if frozen or (bolt>0.55 and bolt<1.8):
				person(60,108,INK,true)
			phone(false)
		"ending_beacon":
			city(true)
			r(0, 8, 78, 130, Color("#4a2835"))
			r(5, 43, 69, 62, Color("#9f5c3d"))
			r(8, 47, 63, 54, INK)
			for shelf in [69, 93]:
				r(8, shelf, 63, 3, Color("#bb7748"))
				r(8, shelf, 63, 1, GOLD)
			for j in 7:
				var x := 12+j%4*15
				var y := 54+int(j/4)*24
				r(x+1,y+14,9,1,GOLD)
				r(x,y,11,4,GOLD)
				r(x+2,y+4,7,3,GOLD)
				r(x+5,y+7,1,5,GOLD)
				r(x+2,y+12,7,2,GOLD)
				r(x+2,y,2,2,Color.WHITE if int(elapsed*5+j)%4 else GOLD)
			person(147,90,INK,true)
			person(209,86,Color("#37243e"))
			r(0,136,320,44,Color("#783f43"))
			r(0,136,320,3,GOLD)
			cup(85,145)
			var y := 150-int(maxf(0,1.6-elapsed)*21)
			canvas.draw_circle(Vector2(155,y),6,GOLD)
			canvas.draw_circle(Vector2(155,y),3,Color("#794645"))
			r(160,y-1,24,3,GOLD)
			r(177,y,3,6,GOLD)
			r(182,y,2,5,GOLD)
		"ending_titan":
			city()
			for i in 52:
				r(i*71%320,i*29%58,1,1,GOLD if int(elapsed+i)%4 else Color.WHITE)
			monitor(182,34,119,78)
			label(190,52,"NAV",GOLD)
			person(111,99,INK)
			r(81,142,61,38,INK)
			r(0,158,320,22,BLUE)
			r(0,158,320,2,GOLD)
		"ending_quant":
			sky(INK,BLUE)
			for i in 9:
				line(160,69,40*i,180,Color("#376286"))
			for i in 6:
				var x := 2+i*31 if i<3 else 227+(i-3)*31
				var y := mini(i,5-i)*12
				r(x,y,28,166-y*2,INK)
				for j in range(y+5,156-y,10):
					r(x+2,j,24,8,BLUE)
					r(x+4,j+3,10,1,Color("#4b689d"))
					for q in 3:
						r(x+16+q*3,j+3,2,2,TEAL if int(elapsed*4+j+q+i)%5 else BLUE)
			monitor(95,18,130,74)
			label(105,36,"ALPHA",ICE)
			person(132,120,INK)
			person(196,115,Color("#313258"),true)
			r(87,157,142,23,INK)
			r(101,157,118,2,TEAL)
		"ending_freedom":
			waterfront(true)
			monitor(17,70,78,54)
			monitor(97,70,80,54)
			r(62,142,102,20,INK)
			for i in 14:
				for j in 4:
					r(65+7*i,144+4*j,5,3,Color("#79596a"))
			cup(190,140)
		"ending_dawn_after_rain":
			waterfront(false)
			for i in 57:
				r(i*61%320,5+posmod(i*33+int(elapsed*6),119),1,3,Color(1,1,1,0.45))
			for i in 54:
				line(176+i,0,64+i,130,Color(1,0.96,0.75,0.18))
			r(67,102,154,71,INK)
			for x in [70,145]:
				r(x,105,72,65,Color("#ffe6b1"))
				for i in 12:
					r(x+6,111+i*5,34+(i*19)%27,1,RED if i%4==0 else BLUE)
			r(236,125,46,37,ICE)
			r(238,127,42,33,INK)
			label(245,148,"04",GOLD)
			cup(28,132)
		"ending_dark_floor":
			city()
			r(0,0,320,180,Color(0.02,0.03,0.1,0.78))
			for y in range(2,127,8):
				r(0,y,320,6,INK)
			for i in 8:
				for j in 5:
					line(142+i*15+j,0,12+i*15+j,176,Color(0.34,0.46,0.69,0.15))
			r(0,127,320,53,Color("#141629"))
			r(86,98,12,33,INK)
			r(36,39,121,79,INK)
			r(40,43,113,71,Color("#111328"))
			r(40,43,113,1,Color("#48516f"))
			phone(true)


# Camera offsets and decoration anchors share the native 320 x 180 plate space.
# Keeping them in one transform prevents lights and signs drifting during a push.
func _anchor(key: String, fallback := Vector2.ZERO) -> Vector2:
	var point: Variant = shot.get(key)
	if point is Array and point.size() >= 2:
		return Vector2(point[0], point[1])
	return fallback


func _camera() -> void:
	var t := 0.65 if frozen else smoothstep(0.0, 6.0, elapsed)
	var zoom := lerpf(shot.get("zoomStart", 1.0), shot.get("zoomEnd", 1.06), t)
	var margin := Vector2(160, 90) * (zoom - 1.0)
	var drift := 6.0 if shot.get("pan", false) else 0.0
	var shift := _anchor("panStart", Vector2(drift, 0)).lerp(_anchor("panEnd", Vector2(-drift, 0)), t)
	if not frozen:
		if shot.get("examOverlay", false) and absf(elapsed - 1.2) < 0.12:
			shift.y += sin(elapsed * 84) * 2.0
		if shot.get("lightning", false) and _flash() > 0.25:
			shift.x += sin(elapsed * 67) * 1.6
	canvas.draw_set_transform((shift.clamp(-margin, margin) - margin).round(), 0, Vector2.ONE * zoom)


func _flash() -> float:
	if frozen:
		return 0.0
	var phase := fmod(elapsed + 4.6, 5.4)
	return maxf(0.0, 1.0 - absf(phase - 0.09) * 7) + maxf(0.0, 0.55 - absf(phase - 0.34) * 5)


func _weather(storm: bool) -> void:
	var count := 81 if storm else 46
	var speed := 144 if storm else 78
	for i in count:
		var y := posmod(i * 29 + int(elapsed * speed), 56 if storm else 74)
		var x := posmod(i * 113 - int(y * 0.42), 320)
		# The rain belongs outside the window, behind the desk and figures.
		if (storm and x > 85) or (not storm and x > 41 and x < 197 and (x < 137 or y < 40)):
			line(x, y, x - 2, y + 5, Color(0.72, 0.84, 1, 0.36))


func _steam(p: Vector2) -> void:
	for strand in 2:
		for i in 14:
			var v := posmod(i * 2 + int(elapsed * 9) + strand * 7, 29)
			var x := p.x + strand * 4 + sin(v * 0.31 + elapsed * 2 + strand) * 2.2
			r(roundi(x), int(p.y) - v, 2, 2, Color(1, 0.94, 0.84, (29 - v) * 0.009))


func _lamp(p: Vector2, slow: bool) -> void:
	var intensity := 1.0 if frozen else 0.53 + 0.47 * cos(elapsed * (2.5 if slow else 11.0))
	for radial in [8, 5, 3]:
		canvas.draw_circle(p, radial, Color(1, 0.03, 0.09, 0.21 * intensity))
	r(int(p.x) - 2, int(p.y), 5, 2, Color(1, 0.12, 0.07, intensity))
	r(int(p.x) - 1, int(p.y), 3, 1, Color(1, 0.85, 0.51, intensity))


func _ambience() -> void:
	if shot.get("glow", false):
		var center := _anchor("glow", Vector2(62, 75))
		var radius := float(shot.glow[2]) if shot.glow is Array and shot.glow.size() >= 3 else 37.0
		for i in range(1, 9):
			canvas.draw_circle(center, roundf(radius * i / 8), Color(1, 0.66, 0.23, 0.026 + 0.012 * sin(elapsed * 2.1)))
	if shot.has("steam"):
		_steam(_anchor("steam"))
	if shot.has("redLed"):
		_lamp(_anchor("redLed"), false)
	if shot.has("redLedSlow"):
		_lamp(_anchor("redLedSlow"), true)
	if shot.get("particles", false):
		var cold: bool = shot.has("redLedSlow") or shot.get("cityLights", false)
		for i in (15 if cold else 36):
			var x := posmod(i * 113 + int(sin(i + elapsed * 0.42) * 4), 320)
			var y := posmod(i * 43 - int(elapsed * (1.2 if cold else 5.5)), 177)
			r(x, y, 1, 1, Color(ICE if cold else GOLD, 0.35 + 0.31 * sin(i + elapsed * 2)))
	if shot.get("clouds", false):
		for i in 8:
			var x := posmod(i * 71 + int(elapsed * 2), 158) - 36
			var y := 16 + i * 37 % 41
			r(x, y, 24, 1, Color(1, 0.8, 0.73, 0.32))
			r(x + 9, y - 1, 11, 1, Color(1, 0.82, 0.75, 0.28))
	if shot.get("powerDown", false):
		var left := PackedVector2Array([Vector2(24, 78), Vector2(69, 80), Vector2(68, 120), Vector2(25, 124)])
		var right := PackedVector2Array([Vector2(86, 82), Vector2(129, 84), Vector2(129, 118), Vector2(86, 120)])
		canvas.draw_colored_polygon(left, Color(INK, smoothstep(0.15, 0.45, elapsed)))
		canvas.draw_colored_polygon(right, Color(INK, smoothstep(0.65, 0.95, elapsed)))
	if shot.get("waterShimmer", false):
		for i in 23:
			var dx := int(12 * sin(elapsed * 2 + i))
			r(200 + dx, 82 + i * 13 % 25, 2 + i % 8, 1, Color(1, 0.97, 0.67, 0.45))
	if shot.get("drips", false):
		for i in 13:
			var y := posmod(i * 39 + int(elapsed * (3 + i % 5)), 70)
			r(119 + i * 47 % 136, y, 1, 3, Color(0.87, 0.98, 1, 0.58))
	if shot.get("cityLights", false):
		for i in 48:
			var x := 151 + i * 41 % 162
			var y := 74 + i * 17 % 66
			r(x, y, 2, 1, Color(GOLD, 0.49 + 0.48 * sin(i * 1.5 + elapsed * 2.3)))


func _exam_panel() -> void:
	var language := get_node("/root/I18n")
	label(96, 42, language.t("cg.exam"), ICE, 137)
	r(96, 48, 136, 1, Color("#498396"))
	var candidate: String = get_node("/root/Game").display_player_name()
	var font := SmaUiTheme.pixel_font_10()
	while font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x > 76:
		candidate = candidate.left(-2) + "…"
	label(96, 64, "DESK-04 / " + candidate, Color.WHITE, 141)
	label(96, 87, "MON 08:45", GOLD)
	r(96, 107, 136, 4, BLUE)
	r(96, 107, int(136 * smoothstep(0, 1.15, elapsed)), 4, TEAL)
	if elapsed < 1.0:
		return
	var y := 74 - int(30 * (1.0 - smoothstep(1, 1.2, elapsed)))
	r(162, y, 70, 24, TEAL)
	r(164, y + 2, 66, 20, Color("#043229"))
	canvas.draw_string(font, Vector2(164, y + 16), language.t("cg.pass"), HORIZONTAL_ALIGNMENT_CENTER, 66, 10, TEAL)
	var burst := (elapsed - 1.2) / 0.6
	if burst >= 0 and burst < 1:
		for i in 18:
			r(197 + int(cos(i * 2.4) * (34 + 14 * burst)), 86 + int(sin(i * 2.4) * (13 + 10 * burst)), 2, 1, Color(GOLD, 1 - burst))


func _crash_panel() -> void:
	# The centre CRT spans x=154..249, y=62..112 on the source plate.
	var pulse := 1.0 if frozen else 0.75 + 0.25 * cos(elapsed * 4.1)
	for y in range(69, 111, 8):
		r(156, y, 92, 1, Color(1, 0.46, 0.51, 0.18))
	for i in 22:
		if not frozen and elapsed * 14 < i:
			break
		var x := 158 + 4 * i
		var y := 70 + i + int(maxi(0, i - 12) * 1.7 + 2.5 * sin(i * 0.87))
		var tint := Color("#ff6268") if i % 5 != 3 else Color("#ffcfa9")
		r(x, y - 3, 1, 8, tint)
		r(x - 1, y - 1, 3, 4, tint)
	r(200, 65, 46, 15, Color(0.86, 0.04, 0.15, pulse))
	label(203, 76, "-18.4%", Color.WHITE)


func _server_room() -> void:
	for i in 36:
		var x: int = [5, 26, 43, 275, 295, 312][i % 6]
		var y := 30 + (i / 6) * 19 + (i % 3) * 3
		r(x, y, 2, 2, Color(TEAL, 0.52 + 0.47 * cos(i * 1.7 + elapsed * 3)))
	var previous := 71
	for i in 24:
		var y := 70 - int(i * 1.45 + 4 * sin(i + elapsed * 0.9))
		var x := 76 + i * 7
		line(x, previous, x, y, TEAL)
		r(x, y, 7, 1, TEAL)
		previous = y
	r(242, previous - 1, 3, 3, Color.WHITE)


func _entrance() -> void:
	if shot.get("ticker", false):
		r(0, 5, 320, 17, INK)
		r(0, 22, 320, 1, BLUE)
		for j in 3:
			var x := j * 242 + (8 if frozen else -int(elapsed * 30) % 242)
			label(x, 17, "NVDO +2.4%", TEAL)
			label(x + 80, 17, "APLA -0.6%", RED)
			label(x + 160, 17, "MKT +0.4%", TEAL)
	if not shot.get("elevator", false) or frozen or elapsed >= 1.6:
		return
	var gap := roundi(160 * smoothstep(0, 1.6, elapsed))
	for x in [-gap, 160 + gap]:
		r(x, 0, 160, 180, INK)
		for i in range(2, 158):
			var value := 0.5 + 0.25 * sin(i * 0.046) + 0.21 * cos(i * 0.1)
			r(x + i, 0, 1, 180, BLUE.lerp(Color("#8c9fb5"), value))
		for dx in [4, 154]:
			r(x + dx, 0, 1, 180, ICE)
		r(x + 3, 125, 153, 4, INK)
		r(x + 3, 126, 153, 1, GOLD)


func _paint_plate() -> void:
	_camera()
	canvas.draw_texture_rect(plate, Rect2(0, 0, 320, 180), false)
	if shot.get("rain", false):
		_weather(shot.scene == "storm_crash")
	if shot.get("lightning", false):
		r(0, 0, 320, 180, Color(0.8, 0.87, 1, 0.32 * _flash()))
	if shot.get("crashOverlay", false):
		_crash_panel()
	if shot.get("examOverlay", false):
		_exam_panel()
	if shot.get("serverLeds", false):
		_server_room()
	if shot.has("towerSign") or shot.get("chapter", 0) == 1:
		var sign := _anchor("towerSign", Vector2(201, 23))
		canvas.draw_string(SmaUiTheme.pixel_font_10(), sign + Vector2(-40, 4),
			"FARVIEW", HORIZONTAL_ALIGNMENT_CENTER, 80, 10, GOLD)
	_ambience()
	canvas.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	_entrance()
	if shot.scene == "chapter_card":
		r(0, 0, 320, 180, Color(0.02, 0.04, 0.13, 0.38))
		_chapter_title(shot.chapter)
