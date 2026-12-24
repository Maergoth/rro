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
var challenge:Dictionary
var started:=0
var elapsed:=0
var hook_ms:=-1
var frames:=0
var pull:=0
var stamina:=0
var distance:=0
var tension:=42
var bend:=42
var strain:=0
var stress:=0
var slack:=0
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

static func approach(value:int,target:int) -> int:
	return value+signi(target-value)*ceili(absi(target-value)/5.)

func step() -> void:
	var pulls:Array=challenge.pulls
	while frames>=pulls[pull][0]:pull+=1
	force=pulls[pull][1] if stamina else 12
	var running:=force>=60
	frames+=1
	tension=approach(tension,force+(77 if held else 0))
	bend=approach(bend,tension)
	strain=strain+1 if tension>challenge.line else maxi(0,strain-2)
	stress=stress+1 if bend>challenge.rod else maxi(0,stress-2)
	slack=slack+1 if tension<26 else 0
	if strain>=7 or stress>=5 or slack>=22:
		finish()
		return
	if tension>=40 and (running or held):stamina=maxi(0,stamina-2)
	distance=maxi(0,distance+((0 if held else 1) if running else (-3 if held else 0)))
	if (not stamina and not distance) or frames>=MAX_FRAMES:finish()

func caption(at:Vector2,text:String,color:Color,pt:int) -> void:
	draw_string(font,at-Vector2(400,0),text,HORIZONTAL_ALIGNMENT_CENTER,800,pt,color)

func gauge(x:float,title:String,value:float,tone:Color) -> void:
	draw_rect(Rect2(x,113,206,10),Color("27445a"))
	draw_rect(Rect2(x,113,206*clampf(value,0.,1.),10),tone)
	caption(Vector2(x+103,99),title,tone,19)

func _draw() -> void:
	if not challenge:return
	var seconds:=elapsed*.001
	var hooked:bool=hook_ms>=challenge.bite
	var running:=hooked and force>=60
	var cast:=smoothstep(0.,.8,seconds)
	var bite:=smoothstep(0.,.13,(elapsed-float(challenge.bite))*.001) if not hooked else 0.
	var flex:=clampf(bend/float(challenge.rod),0.,1.3) if hooked else 0.
	var far:=clampf(distance/float(challenge.distance),0.,1.3)
	var bob:=Vector2(800.+14.*sin(seconds*2.7),468.+5.*sin(seconds*4.)+32.*bite)
	if hooked:
		bob+=Vector2((94.+58.*far)*sin(frames*.087)+sin(frames*.4)*9.,(1.-far)*184.+(10. if running else 3.)*sin(seconds*14.))
	var tip:=Vector2(1124.+18.*sin(seconds*2.1)-flex*125.,300.+sin(seconds*3.)*7.+flex*122.-120.*(1.-cast))
	bob=tip.lerp(bob,cast)-Vector2(0.,sin(PI*cast)*122.)
	var base:=Vector2(1458,966)
	var a:=base
	for i in 9:
		var t:=(i+1)/9.
		var b:=base.lerp(tip,t)+Vector2(63.,-135.)*sin(PI*t)*flex
		draw_line(a,b,INK,25.-i*2.5,true)
		draw_line(a,b,RED if stress else Color("29736e"),20.-i*2.1,true)
		draw_line(a,b,Color("92e3d8"),2,true)
		draw_line(a.lerp(b,.95),b,GOLD,19.-i*2.,true)
		draw_circle(b-Vector2(5.,0.),7.-i*.47,INK,false,2.,true)
		a=b
	var line:=PackedVector2Array()
	for i in 23:
		var t:=i/22.
		line.append(tip.lerp(bob,t)+Vector2(0.,sin(t*PI)*maxf(0.,64.-tension*.75)))
	draw_polyline(line,RED if strain else Color("eefcffe3"),2.,true)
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
	var title:="Watch the bobber"
	var hint:="Click or press Space when it plunges   ·   Esc to reel in"
	if hooked:
		draw_style_box(card,Rect2(313,48,974,106))
		gauge(343,"Fish energy",stamina/float(challenge.stamina),MINT)
		gauge(577,"Line tension",tension/float(challenge.line),RED if strain or slack else GOLD if tension>challenge.line*.82 else MINT)
		gauge(811,"Rod bend",flex,RED if stress else GOLD if flex>.82 else MINT)
		gauge(1045,"Line out   %.1f m"%(distance*.05),far,PAPER)
		title="Reel it in" if not stamina else "Fish running   ·   Ease off" if running else "Hold to reel"
		if slack:title="Slack line   ·   Reel now"
		elif strain or stress:title="Too much tension   ·   Release"
		hint="Hold left mouse or Space to reel   ·   Release to give line   ·   Esc to stop"
	if submitted:title="Reeling in…"
	draw_style_box(card,Rect2(405,752,790,112))
	caption(Vector2(800,798),title,RED if stress or strain or slack else GOLD if running or not hooked else MINT,29)
	caption(Vector2(800,835),hint,PAPER,19)
