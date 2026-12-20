extends Control
## The server supplies timed strikes. Only the input times go back.
const UI=preload("res://scripts/atlas_ui.gd")
const PAPER=UI.PAPER
const INK=UI.INK
const MINT=UI.MINT
const GOLD=UI.GOLD
const RED=Color("ff806a")
const BOB=Vector2(800,468)
var challenge:Dictionary
var marks:Array
var taps:Array[int]=[]
var started:=0
var elapsed:=0
var cost:=0
var next:=0
var flash:=0
var success:=false
var submitted:=false
var font:=UI.font(710)
var card:=UI.box(Color("092839f2"),Color("b7dcdf66"),20)
signal reeled(times:Array)

func start(data:Dictionary) -> void:
	challenge=data
	marks=data.marks
	started=Time.get_ticks_msec()
	size=Vector2(1600,900)
	mouse_filter=MOUSE_FILTER_STOP

func tick(time:int) -> void:
	if submitted:return
	elapsed=time
	while next<marks.size() and time>marks[next]+challenge.window:
		next+=1
		cost+=1
		flash=time+310
		success=false
	if time>marks.back()+challenge.window:
		submitted=true
		reeled.emit(taps)
	queue_redraw()

func _process(_delta:float) -> void:
	tick(Time.get_ticks_msec()-started)

func strike(time:int) -> bool:
	tick(time)
	if submitted or taps.size()>=48 or (taps and time-taps.back()<75):return false
	taps.append(time)
	flash=time+270
	success=next<marks.size() and time>=marks[next]-challenge.window
	if success:next+=1
	else:cost+=1
	return success

func caption(at:Vector2,text:String,color:Color,pt:int) -> void:
	draw_string(font,at-Vector2(400,0),text,HORIZONTAL_ALIGNMENT_CENTER,800,pt,color)

func _draw() -> void:
	var seconds:=elapsed*.001
	var lift:=clampf((flash-elapsed)/300.,0.,1.) if success else 0.
	var cast:=smoothstep(0.,.8,seconds)
	var bob:=BOB+Vector2(sin(seconds*2.7)*14.,5.*sin(seconds*4.)-lift*16.)
	var tip:=Vector2(1130.,305.)+Vector2(24.*sin(seconds*2.1),21.*sin(seconds*5.)-lift*72.-120.*(1.-cast))
	bob=tip.lerp(bob,cast)-Vector2(0.,sin(PI*cast)*122.)
	var accent:Color=MINT if success else RED
	var base:=Vector2(1458,966)
	# Tapered rod, wraps, ceramic guides and a bow in the fishing line.
	for i in 5:
		var a:=base.lerp(tip,i*.2)
		var b:=base.lerp(tip,(i+1)*.2)
		draw_line(a,b,INK,25-i*4,true)
		draw_line(a,b,Color("29736e"),19-i*4,true)
		draw_line(a,b,Color("92e3d8"),2,true)
		draw_line(a.lerp(b,.92),b,GOLD,18-i*3,true)
		draw_circle(b-Vector2(5.,0.),7.-i*.74,INK,false,3.,true)
	var line:=PackedVector2Array()
	for i in 23:
		var t:=i/22.
		line.append(tip.lerp(bob,t)+Vector2(0.,(1.-lift)*sin(t*PI)*33.))
	draw_polyline(line,Color("eefcffe3"),1.8,true)
	var diff:float=marks[next]-elapsed if next<marks.size() else 3000.
	var in_window:bool=absf(diff)<=challenge.window
	var radius:=clampf(49.+(diff-challenge.window)*.074,28.,140.)
	if cast>.96:
		for i in 3:
			var wave:=fposmod(seconds*.86+i/3.,1.)
			draw_set_transform(bob,0.,Vector2(1.,.36))
			draw_circle(Vector2.ZERO,14.+72.*wave,Color(PAPER,(1.-wave)*.64),false,2.5,true)
			draw_set_transform(Vector2.ZERO,0.,Vector2.ONE)
	draw_line(bob-Vector2(0,24),bob,INK,4.,true)
	draw_circle(bob,14.,INK,true,-1.,true)
	draw_circle(bob,11.,RED,true,-1.,true)
	draw_line(bob-Vector2(10,1),bob+Vector2(10,-1),PAPER,6.,true)
	if next<marks.size() and cast>.96:
		draw_circle(bob,48.,Color(INK,.67),false,8.,true)
		draw_circle(bob,48.,MINT if in_window else PAPER,false,3.,true)
		if diff<1550.:draw_circle(bob,radius,MINT if in_window else GOLD,false,5.,true)
	draw_style_box(card,Rect2(471,47,658,116))
	caption(Vector2(800,89),"Fish difficulty %d   ·   Line strength %d/%d"%[challenge.difficulty,maxi(0,1+challenge.misses-cost),1+challenge.misses],PAPER,22)
	for i in marks.size():
		var x:=800+(i-(marks.size()-1)*.5)*44
		draw_circle(Vector2(x,126),10.,MINT if i<next and taps.any(func(t):return absf(t-marks[i])<=challenge.window) else RED if i<next else UI.RULE)
	var word:="Strike!" if in_window else "Watch the float"
	if submitted:word="Reeling in…"
	elif elapsed<flash:word="Hooked!" if success else "Missed"
	elif cost>challenge.misses:word="The fish got away"
	draw_style_box(card,Rect2(415,746,770,120))
	caption(Vector2(800,793),word,accent if elapsed<flash else MINT if in_window else GOLD,30)
	caption(Vector2(800,833),"Click or Space when the rings turn green     ·     Esc to reel in",PAPER,20)
