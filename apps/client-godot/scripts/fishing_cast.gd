extends Control
## Preview the server's fishing-fight.ts in fixed 50 ms steps. The server
## receives the hook time and button edges once, never client scores.
const UI=preload("res://scripts/atlas_ui.gd")
const PAPER=UI.PAPER
const INK=UI.INK
const MINT=UI.MINT
const GOLD=UI.GOLD
const RED=Color("ff806a")
const TICK:=50
const MAX_FRAMES:=640
const WARNING_FRAMES:=25
var challenge:Dictionary
var started:=0
var elapsed:=0
var hook_ms:=-1
var frames:=0
var pull:=0
var stamina:=0
var distance:=0
var tension:=42
var last_tension:=42
var limit:=0
var force:=0
var held:=false
var changes:Array[int]=[]
var submitted:=false
var font:=UI.font(710)
var card:=UI.box(Color("092839f2"),Color("b7dcdf66"),20)
signal reeled(inputs:Dictionary)

func start(data:Dictionary) -> void:
	challenge=data
	stamina=data.stamina
	distance=data.distance
	limit=floori((data.rod+data.line+mini(data.rod,data.line))/3.)
	started=Time.get_ticks_msec()
	size=Vector2(1600,900)
	mouse_filter=MOUSE_FILTER_STOP

func finish() -> void:
	submitted=true
	set_process(false)
	reeled.emit({"hookMs":hook_ms,"frames":frames,"changes":changes.duplicate()})

func tick(time:int) -> void:
	if submitted:return
	elapsed=maxi(elapsed,time)
	if hook_ms<0:
		if elapsed>challenge.bite+challenge.window:finish()
	else:
		while not submitted and (frames+1)*TICK<=elapsed-hook_ms:
			step()
	queue_redraw()

func _process(_delta:float) -> void:
	tick(Time.get_ticks_msec()-started)

func reel(pressed:bool,time:int) -> bool:
	tick(time)
	if submitted or held==pressed:return false
	held=pressed
	if hook_ms<0:
		hook_ms=elapsed
		if elapsed<challenge.bite:
			finish()
			return false
		return true
	# A press and release within the same tick cancel each other.
	if changes and changes.back()==frames:changes.pop_back()
	else:changes.append(frames)
	return false

func step() -> void:
	var pulls:Array=challenge.pulls
	while frames>=pulls[pull][0]:pull+=1
	force=pulls[pull][1] if stamina else 12
	var running:=force>=60
	frames+=1
	last_tension=tension
	# The red ends of the one visible scale are the grace periods.
	# Never jump into either of them or apply damage after a correction.
	if held:
		if tension>=limit:tension+=1
		elif running:tension=mini(limit,tension+floori(force/20.))
		else:tension+=clampi(58+force-tension,-4,4)
	else:
		if tension<=WARNING_FRAMES:tension-=1
		else:
			var target:=floori(force*.7) if running else WARNING_FRAMES
			tension+=clampi(target-tension,-4,4)
	if tension>=limit+WARNING_FRAMES or tension<=0:
		finish()
		return
	if tension>=40 and (running or held):stamina=maxi(0,stamina-2)
	distance=maxi(0,distance+((0 if held else 1) if running else (-3 if held else 0)))
	if (not stamina and not distance) or frames>=MAX_FRAMES:finish()

func caption(at:Vector2,text:String,color:Color,pt:int) -> void:
	draw_string(font,at-Vector2(400,0),text,HORIZONTAL_ALIGNMENT_CENTER,800,pt,color)

func guidance() -> String:
	if tension<=WARNING_FRAMES:return "Taking up slack" if held else "Slack line   ·   Hold to reel"
	if tension>=limit:return "Too tight   ·   Release now" if held else "Easing the line"
	if force>=60 and tension>=46:return "Fish running   ·   Release to give line" if held else "Let the fish run"
	if not stamina:return "Hold to bring it in"
	return "Hold to reel"

func gauge(value:float,tone:Color) -> void:
	var full:=float(limit+WARNING_FRAMES)
	var left:=Vector2(532.,770.)
	var right:=Vector2(1068.,770.)
	var edge:=(right-left)*WARNING_FRAMES/full
	var safe:=edge+(right-left)*.07
	# The pointer travels all the way to the end before a break. There
	# are no separate rod, fish energy or distance readings to track.
	draw_line(left,right,INK,22.,true)
	draw_line(left,right,RED.darkened(.18),12.,true)
	draw_line(left+edge,right-edge,GOLD.darkened(.14),12.,true)
	draw_line(left+safe,right-safe,MINT.darkened(.18),12.,true)
	for mark:Vector2 in [left+edge,right-edge]:
		draw_line(mark-Vector2.DOWN*10.,mark+Vector2.DOWN*10.,PAPER,2.,true)
	var marker:=left.lerp(right,value/full)
	draw_circle(marker,15.,INK,true,-1.,true)
	draw_circle(marker,12.,PAPER,true,-1.,true)
	draw_circle(marker,7.,tone.darkened(.16),true,-1.,true)
	caption(Vector2(532,809),"Slack",RED if tension<=WARNING_FRAMES else PAPER,18)
	caption(Vector2(800,809),"Tension",UI.DIM,18)
	caption(Vector2(1068,809),"Tight",RED if tension>=limit else PAPER,18)

func _draw() -> void:
	if not challenge:return
	var seconds:=elapsed*.001
	var hooked:bool=hook_ms>=challenge.bite
	var running:=hooked and force>=60
	var cast:=smoothstep(0.,.8,seconds)
	var bite:=smoothstep(0.,.13,(elapsed-float(challenge.bite))*.001) if not hooked else 0.
	var fraction:=clampf((elapsed-hook_ms-frames*TICK)/float(TICK),0.,1.)
	var load_now:=lerpf(last_tension,tension,fraction) if hooked else 42.
	var flex:=load_now/limit if hooked else 0.
	var strain:=tension>=limit
	var slack:=tension<=WARNING_FRAMES
	var far:=clampf(distance/float(challenge.distance),0.,1.3)
	var bob:=Vector2(800.+14.*sin(seconds*2.7),468.+5.*sin(seconds*4.)+32.*bite)
	if hooked:
		var swim:=(elapsed-hook_ms)*.001
		var energy:=stamina/float(challenge.stamina)
		bob+=Vector2((30.+122.*energy)*sin(swim*1.74)+sin(swim*8.)*9.*energy,(1.-far)*184.+(10. if running else 3.)*sin(seconds*14.))
	var tip:=Vector2(1124.+18.*sin(seconds*2.1)-flex*125.,300.+sin(seconds*3.)*7.+flex*122.-120.*(1.-cast))
	bob=tip.lerp(bob,cast)-Vector2(0.,sin(PI*cast)*122.)
	var base:=Vector2(1458,966)
	var a:=base
	for i in 9:
		var t:=(i+1)/9.
		var b:=base.lerp(tip,t)+Vector2(63.,-135.)*sin(PI*t)*flex
		draw_line(a,b,INK,25.-i*2.5,true)
		draw_line(a,b,RED if strain else Color("29736e"),20.-i*2.1,true)
		draw_line(a,b,Color("92e3d8"),2,true)
		draw_line(a.lerp(b,.95),b,GOLD,19.-i*2.,true)
		draw_circle(b-Vector2(5.,0.),7.-i*.47,INK,false,2.,true)
		a=b
	var line:=PackedVector2Array()
	for i in 23:
		var t:=i/22.
		line.append(tip.lerp(bob,t)+Vector2(0.,sin(t*PI)*maxf(0.,73.-load_now*.92)))
	draw_polyline(line,RED if strain or slack else Color("eefcffe3"),2.,true)
	if cast>.96:
		for i in 3:
			var wave:=fposmod(seconds*(1.5 if running or bite else .72)+i/3.,1.)
			draw_set_transform(bob,0.,Vector2(1.,.36))
			draw_circle(Vector2.ZERO,10.+(110. if running or bite else 54.)*wave,Color(PAPER,(1.-wave)*.64),false,2.5,true)
		draw_set_transform(Vector2.ZERO,0.,Vector2.ONE)
	draw_line(bob-Vector2(0,31),bob,INK,5.,true)
	draw_circle(bob,14.,INK,true,-1.,true)
	draw_circle(bob,11.,RED,true,-1.,true)
	draw_line(bob-Vector2(10,1),bob+Vector2(10,-1),PAPER,6.,true)
	if bite:draw_line(bob-Vector2(26,6),bob+Vector2(26,-6),Color(PAPER,.7),4.,true)
	if hooked and not submitted:
		var tone:Color=RED if strain or slack else GOLD if running else MINT
		draw_style_box(card,Rect2(458,694,684,170))
		caption(Vector2(800,737),guidance(),tone,29)
		gauge(load_now,tone)
		caption(Vector2(800,844),"Hold left mouse or Space to reel   ·   Release to ease off   ·   Esc to stop",PAPER,18)
		return
	draw_style_box(card,Rect2(405,752,790,112))
	if submitted:
		caption(Vector2(800,818),"Reeling in…",PAPER,29)
		return
	caption(Vector2(800,798),"Set the hook!" if bite else "Watch the bobber",GOLD,29)
	caption(Vector2(800,835),"Click or press Space when it plunges   ·   Esc to reel in",PAPER,19)
