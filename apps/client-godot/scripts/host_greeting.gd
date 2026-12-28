extends Control
## A single unobtrusive, time-limited prompt. Select the most urgent
## visible group, using actual guest feet and the host's predicted position.
const UI=preload("res://scripts/atlas_ui.gd")
const Sight=preload("res://scripts/face_hint.gd")
const Bindings=preload("res://scripts/control_bindings.gd")
const FT:=.3048
const LABELS:=["Acknowledge","Welcome","Open the door","Smile","Wave goodbye","Thank guests","Hold the door"]
const RANGE:=[15,10,5,10,15,10,5]
const WINDOW:=3000
var game
var pool:={}
var attempts:={}
var consumed:={}
var until:=0
var selected:=""
var step:=-1
var pending:=""
var next:=0
var message:=""
var success:=false
var activity:=0
var style:=UI.box(Color("0e2b3af4"),Color("72cbb5"),16)
var font:=UI.font(740)

func setup(host) -> void:
	game=host
	mouse_filter=MOUSE_FILTER_IGNORE
	hide()
	if host.realtime.has_signal("command_acknowledged"):
		host.realtime.command_acknowledged.connect(_ack)
		host.realtime.command_rejected.connect(_reject)

func sync(s:Dictionary,role:String,now:=Time.get_ticks_msec()) -> void:
	pool={}
	var shift:Dictionary=s.get("shift",{})
	if role!="host-busser" or not shift.has("hostVisits") or shift.get("serviceMode")!="open":
		reset()
		return
	var following:={}
	for task in s.get("tasks",[]):
		if task.get("context",{}).get("escort",{}).has("ledAt"):following[task.partyId]=true
	for slot in s.get("dutySlots",[]):
		var npc=slot.get("npc")
		if npc and npc.get("leadingPartyId"):following[npc.leadingPartyId]=true
	for party in s.get("parties",[]):
		if party.get("kind")!="npc" or following.has(party.id):continue
		var arriving:bool=party.state=="waiting"
		var left:=25000-int(s.serverTime)+int(party.admittedAt) if arriving else 0
		if arriving and left<=0:continue
		pool[party.id]={"kind":0 if arriving else 3,"end":now+left if arriving else 0,
			"label":"Arriving" if arriving else str(party.get("tableLabel") if party.get("tableLabel") else "Guests"),
			"flags":0}
	for row in shift.hostVisits:
		if row.get("leftAt"):
			pool[row.id]={"kind":4,"end":now+90000-int(s.serverTime)+int(row.leftAt),"label":"Leaving","flags":0}
		if pool.has(row.id):pool[row.id].flags=int(row.flags)
	for id in consumed.keys():
		if not pool.has(id):consumed.erase(id)
	for id in attempts.keys():
		if not pool.has(id):attempts.erase(id)
	if selected and not current():dismiss()

func current() -> bool:
	if not selected or not pool.has(selected) or step<0:return false
	var item:Dictionary=pool[selected]
	return (int(item.flags)|int(consumed.get(selected,0)))&(1<<step)==0 and item.kind==(4 if step>3 else 3 if step==3 else 0)

func dismiss() -> void:
	selected=""
	step=-1
	hide()

func reset() -> void:
	pending=""
	pool.clear()
	attempts.clear()
	consumed.clear()
	message=""
	next=0
	dismiss()

func _next(id:String,g:Dictionary,host:Vector2,door:Vector2,now:int) -> int:
	var entry:Dictionary=pool[id]
	if entry.end and entry.end<now:return -1
	var kind:int=entry.kind
	if bool(g.get("leaving"))!=(kind==4) or g.get("queued"):return -1
	if kind==3 and (g.get("trip") or g.get("sit",0.)<.95):return -1
	var point:Vector3=g.actor.position
	var target:=Vector2(point.x,point.z)
	var near:=target.distance_to(host)
	var lobby:=door.distance_to(host)
	var bits:int=entry.flags|int(consumed.get(id,0))
	var tried:Dictionary=attempts.get(id,{})
	for n in range(kind,kind+(1 if kind==3 else 3)):
		if bits&(1<<n) or (tried.has(n) and tried[n]<=now):continue
		var reach:float=RANGE[n]*FT
		if kind!=3 and lobby>reach:continue
		if n in [2,6]:
			if target.distance_to(door)>reach+.25 or near>reach:continue
		elif near>reach:continue
		return n
	return -1

func tick(hud,enabled:bool,now:=Time.get_ticks_msec()) -> void:
	if not enabled or pending:
		if pending and now>=activity+8500:
			pending=""
			game.show_status("Host response timed out. Check the party.")
		if visible:hide()
		return
	if not pool and not message:
		if visible:dismiss()
		return
	var anchor:Label=hud.info
	var w:=minf(420.,hud.size.x-16.)
	size=Vector2(w,46.)
	position=Vector2(clampf(anchor.position.x+anchor.size.x*.5-w*.5,8.,hud.size.x-w-8.),anchor.position.y-56.)
	if position.y<60.:position.y=anchor.position.y+anchor.size.y+8.
	if now<next:
		visible=not message.is_empty()
		if visible:queue_redraw()
		return
	message=""
	var view=hud.room.iso
	var actor_map:Dictionary=view.diners.guests
	var host:Vector2=hud.room.motion.position*.5
	var entry:Dictionary=hud.data.layout.get("entrance",{})
	var elevation=hud.room.motion.get("elevation")
	var height:=float(elevation) if elevation!=null else 0.
	var level:=roundi(height/3.)
	var upper:Array=hud.data.layout.get("site",{}).get("upper",[])
	var deck:Dictionary=upper[level-1] if level>0 and level<=upper.size() else hud.data.layout
	if not entry.has("x"):
		dismiss()
		return
	var door:=Vector2(entry.x,entry.y)*.5
	var winner:=""
	var choice:=-1
	var best:=-INF
	var forward:Vector3=-view.lens.basis.z
	for id in pool:
		var g:Dictionary=actor_map.get(id+"/0",{})
		if not g or not is_instance_valid(g.get("actor")):continue
		var n:=_next(id,g,host,door,now)
		if n<0:continue
		var target:Vector3=g.actor.position
		if absf(height-level*3.)>.01 or absf(target.y-height)>.5 or (n!=3 and level):continue
		var pt:=Vector2(target.x,target.z)
		var face:float=Vector2(forward.x,forward.z).dot((pt-host).normalized())
		if face<.12 and pt.distance_to(host)>.82:continue
		var priority:=face+(2. if n!=3 else 0.)+(1. if selected==id and step==n else 0.)+(1.5 if n in [2,6] else 0.)
		if priority<=best:continue
		if not Sight.clear_line(host*2.,(pt if n==3 else door)*2.,deck.get("walls",[])):continue
		best=priority
		winner=id
		choice=n
	if not winner:
		dismiss()
		return
	selected=winner
	step=choice
	if not attempts.has(winner):attempts[winner]={}
	if not attempts[winner].has(step):attempts[winner][step]=now+WINDOW
	until=attempts[winner][step]
	activity=now
	show()
	queue_redraw()

func act(hud,now:=Time.get_ticks_msec()) -> bool:
	if not visible or pending or now<next or not current() or now>=until:return false
	var prior:=selected
	var stage:=step
	tick(hud,true,now)
	if selected!=prior or step!=stage:return false
	pending=game.realtime.send_command("host.welcome",game.current_shift_id,{"partyId":selected,"step":step})
	hide()
	return true

func _ack(id:String,result:Dictionary) -> void:
	if not pending or id!=pending:return
	pending=""
	var party:String=result.partyId
	consumed[party]=int(consumed.get(party,0))|(1<<int(result.step))
	next=Time.get_ticks_msec()+365
	message=str(result.description)+"   ·   +1 XP"
	success=true
	dismiss()

func _reject(id:String,reason:String) -> void:
	if not pending or id!=pending:return
	pending=""
	message=reason
	success=false
	next=Time.get_ticks_msec()+1100
	dismiss()

func _draw() -> void:
	draw_style_box(style,Rect2(Vector2.ZERO,size))
	if message:
		draw_string(font,Vector2(9,29),message,HORIZONTAL_ALIGNMENT_CENTER,size.x-18,15,Color("a6f7cc" if success else "ffbd90"))
	elif current():
		var label:="%s    %s   ·   %s   ·   %d ft"%[Bindings.shortcut(KEY_Z),pool[selected].label,LABELS[step],RANGE[step]]
		var t:=clampf(float(until-activity)/WINDOW,0.,1.)
		var pt:=16 if size.x>355 else 13
		draw_string(font,Vector2(8,26),label,HORIZONTAL_ALIGNMENT_CENTER,size.x-16,pt,Color("ffefd4"))
		draw_line(Vector2(14,37),Vector2(14+(size.x-28.)*t,37),Color("74dfc1" if t>.3 else "ffc169"),3.,true)
