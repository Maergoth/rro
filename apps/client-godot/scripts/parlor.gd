extends ColorRect
## A leased cabinet has one shooter. Spectators and the other player
## receive compact poses at up to 6 Hz, outside ordinary room snapshots.
const UI=preload("res://scripts/atlas_ui.gd")
const ART=preload("res://scripts/parlor_art.gd")
const SCRIPTS={"pool-table":"parlor_pool","dart-board":"parlor_darts","pinball":"parlor_pinball"}
var host
var machine
var channel:Dictionary
var status:Label
var shell:=Control.new()
var pending:=false
var period:=0.
var elapsed:=0.
var last_pose:=[]
var ended:=false
var fans:=0
var contest:Dictionary={}
var choices:Array[Button]=[]
var queued:Dictionary={}
var command:=""
var notice:=""
var notice_until:=0
var last_header:Array=[]
const STAKES:=[0,500,2500,10000]
const RULE_LABELS:={"eight":"8-ball","nine":"9-ball","pin":"1 ball each","301":"301"}
var stake:=0
var rules:="nine"
signal closed

func enter(game,where:Dictionary) -> void:
	host=game
	channel=where.duplicate()
	if channel.sku=="pinball":rules="pin"
	if channel.sku=="dart-board":rules="301"
	name="Parlor"
	color=Color("090f19d8")
	mouse_filter=MOUSE_FILTER_STOP
	add_child(shell)
	shell.size=Vector2(1280,786)
	resized.connect(_fit)
	_fit()
	UI.block(shell,Rect2(0,0,1280,63),Color("0c1a28"))
	UI.text(shell,Rect2(20,0,172,63),ART.TITLES[channel.sku],26,Color("ffe390"),800)
	status=UI.text(shell,Rect2(196,0,842,63),"Connecting…",19,Color("d4f7ed"),640,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 3:
		var button:=UI.button(shell,Rect2(858-189*i,8,178,46),"",choose.bind(i))
		button.focus_mode=FOCUS_NONE
		UI.skin(button,Color("146658") if i==0 else Color("243749"),Color("59958c"),Color("267b71"),14)
		button.hide()
		choices.append(button)
	var back:=UI.button(shell,Rect2(1060,8,200,46),"Leave    Esc",close)
	back.focus_mode=FOCUS_NONE
	UI.skin(back,Color("243749"),Color("4b6075"),Color("344e64"),14)
	send("open")

func _fit() -> void:
	shell.scale=Vector2.ONE*minf((size.x-30.)/1280.,(size.y-20.)/786.)
	shell.position=(size-shell.size*shell.scale)*.5

func _input(event:InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func _process(dt:float) -> void:
	if ended or not is_instance_valid(machine):return
	elapsed+=dt
	if pending:return
	if queued:
		var next:=queued
		queued={}
		send(str(next.action),next)
		return
	period-=dt
	if period>0:return
	period=1./6. if machine.watching or fans or contest else 1.
	send("sync")

func choose(index:int) -> void:
	if ended or queued or command or not choices[index].visible:return
	var action:Dictionary=choices[index].get_meta("action")
	if action.action in ["stake","rules"]:
		if action.action=="stake":
			stake=(stake+1)%STAKES.size()
			choices[index].text=wager()
		else:
			rules="eight" if rules=="nine" else "nine"
			choices[index].text=RULE_LABELS[rules]+"   ↔"
		choices[0].text="Offer $%d each"%(int(STAKES[stake])*.01) if stake else "Ask to play"
		status.text="Leaving after play forfeits" if stake else "Watching live"
		if channel.sku=="pinball":status.text+="   ·   One ball each, 90s"
		return
	# Retain the particular offer the host clicked, even if a sync with
	# a new applicant is already on its way back.
	queued=channel.merged(action)
	if action.action=="ask":
		queued.stakeCents=STAKES[stake]
		queued.rules=rules
	last_header.clear()
	for button in choices:button.disabled=true

func send(action:String,envelope:Dictionary={}) -> void:
	var body:=channel.duplicate() if envelope.is_empty() else envelope
	body.action=action
	if action=="sync" and channel.sku=="pool-table" and not machine.watching and not contest:
		# Keep a solo shot locally until the balls stop. A new spectator can
		# join after the break without a stream of poses while nobody watches.
		if machine.table.phase!=machine.Rack.Phase.ROLL:machine.stroke.clear()
		if not fans:machine.shared_stroke=false
	if action=="sync" and not machine.watching and (fans or contest):
		if channel.sku=="pool-table" and machine.stroke and not machine.shared_stroke:
			body.merge(machine.stroke)
			if contest:machine.stroke={}
			else:
				body.replayMs=clampi(Time.get_ticks_msec()-machine.stroke_start_ms,0,12500)
				machine.shared_stroke=true
			last_pose.clear()
		elif channel.sku=="pool-table" and (contest or machine.table.phase==machine.Rack.Phase.ROLL):
			if elapsed<.5:return
		elif channel.sku=="pinball" and contest:
			if machine.inputs.is_empty() and elapsed<1.:return
			body.inputs=machine.inputs
			machine.inputs=[]
			last_pose=machine.pack_state()
		else:
			var pose:Array=machine.pack_state()
			if pose==last_pose and elapsed<1.:return
			last_pose=pose.duplicate()
			body.frame=pose
			if channel.sku=="dart-board" and contest:
				body.darts=machine.releases.duplicate()
				body["pass"]=machine.turn!=machine.seat
	if action!="sync":command=action
	pending=true
	elapsed=0.
	if action=="open":host.api.post_json("/v1/parlor",body,opened.bind(weakref(self),host.api,channel))
	else:host.api.post_json("/v1/parlor",body,received)

# An early Escape can unload the game before the lease reaches us. Free that
# particular lease as soon as it arrives, without touching a newer visit.
static func opened(ok:bool,data:Dictionary,code:int,reference:WeakRef,api,where:Dictionary) -> void:
	var screen=reference.get_ref()
	if screen and screen.is_inside_tree() and not screen.is_queued_for_deletion():
		screen.received(ok,data,code)
	elif ok and data.has("lease") and is_instance_valid(api) and api.is_inside_tree():
		api.post_json("/v1/parlor",where.merged({"action":"leave","lease":data.lease}),Callable())

func received(ok:bool,data:Dictionary,_code:int) -> void:
	pending=false
	command=""
	if is_queued_for_deletion() or not is_inside_tree():return
	if data.has("cashCents"):refresh_wallet(host,data.cashCents)
	if not ok or data.get("ended",false):
		ended=true
		for button in choices:button.hide()
		status.size.x=842.
		status.text=data.get("message","Game ended" if ok else "Connection interrupted")
		if is_instance_valid(machine):machine.process_mode=PROCESS_MODE_DISABLED
		get_tree().create_timer(1.6).timeout.connect(close)
		return
	var fresh:bool=channel.get("epoch",0)!=data.get("epoch",0) or channel.get("serial",-1)!=data.get("match",{}).get("serial",-1)
	channel.lease=data.lease
	channel.seq=data.seq
	channel.epoch=data.get("epoch",0)
	contest=data.get("match",{})
	if contest:channel.serial=contest.serial
	else:channel.erase("serial")
	if not is_instance_valid(machine):
		machine=load("res://scripts/"+SCRIPTS[channel.sku]+".gd").new()
		machine.watching=bool(data.watching)
		if "sound" in machine:machine.sound=host.get("sound")
		UI.place(shell,machine,Rect2(0,63,1280,720))
		if machine.watching:machine.mouse_filter=MOUSE_FILTER_IGNORE
		else:machine.grab_focus()
	fans=int(data.viewers)
	var frame:Array=data.get("frame",[])
	if "names" in machine:
		machine.names=contest.get("names",[data.get("hostName","You"),"Guest"])
	if machine.has_method("set_seat") and (fresh or machine.watching!=bool(data.watching)):
		machine.set_seat(int(contest.get("seat",-1)),bool(data.watching),frame)
		last_pose.clear()
		period=0.
	elif data.has("snapshot"):machine.reconcile(frame,data.snapshot,last_pose)
	elif machine.watching and frame:machine.accept_state(frame)
	if machine.watching and data.has("replay"):machine.play_replay(data.replay)
	if fans or contest:period=minf(period,.16)
	else:last_pose.clear()
	header(data)

func wager() -> String:
	return "Wager   $%d   ↻"%(int(STAKES[stake])*.01) if stake else "No wager   ↻"

func option(index:int,caption:String,action:String,request:="") -> void:
	var button:=choices[index]
	button.text=caption
	button.set_meta("action",{"action":action,"request":request})
	button.disabled=not queued.is_empty()
	button.show()
	status.size.x=button.position.x-status.position.x-18

func header(data:Dictionary) -> void:
	if data.get("notice"):
		notice=data.notice
		notice_until=Time.get_ticks_msec()+2600
	var note:=notice if Time.get_ticks_msec()<notice_until else ""
	# Keep a held mouse press intact when a new aim pose arrives.
	var state:=[contest,machine.watching,fans,note,data.get("request"),data.get("busy"),data.get("retry"),queued.is_empty()]
	if state==last_header:return
	last_header=state
	for button in choices:button.hide()
	status.size.x=842.
	if contest:
		notice_until=0
		var seat:=int(contest.seat)
		var turn:=int(contest.turn)
		var who:=str(contest.names[turn])
		var opponent:=str(contest.names[1-turn])
		if contest.finished:
			status.text="Tie" if contest.get("draw",false) else "You won" if seat==turn else who+" won"
			if int(contest.get("stakeCents",0)):
				status.text+="   ·   Wagers returned" if contest.get("draw",false) else "   ·   $%d pot"%(int(contest.stakeCents)*.02)
			elif seat>=0:
				match contest.get("again",""):
					"sent":status.text+="   ·   Rematch requested"
					"received":option(0,"Accept rematch","rematch")
					_:option(0,"Rematch","rematch")
		elif seat==turn:status.text="Your turn   ·   vs "+opponent
		elif seat>=0:status.text=who+"’s turn"
		else:status.text="Watching "+who+" vs "+opponent
		if not contest.finished and int(contest.get("stakeCents",0)):status.text+="   ·   $%d pot"%(int(contest.stakeCents)*.02)
		if contest.has("scores"):status.text+="   ·   %s %d – %d %s"%[contest.names[0],contest.scores[0],contest.scores[1],contest.names[1]]
		if contest.has("seconds"):status.text="%ds left   ·   "%int(contest.seconds)+status.text
		if seat==0:
			var caption:="Forfeit" if not contest.finished and int(contest.get("stakeCents",0)) else "End match"
			option(1 if choices[0].visible else 0,caption,"solo")
	elif data.has("request"):
		var terms:Dictionary=data.get("terms",{})
		var stake_cents:=int(terms.get("stakeCents",0))
		var offer:=str(RULE_LABELS[terms.get("rules",rules)])
		if stake_cents:offer+="   ·   $%d each"%(stake_cents*.01)
		if machine.watching:
			status.text="Waiting for the host   ·   "+offer
			option(0,"Cancel request","cancel",data.request)
		else:
			status.text=str(data.applicant)+" wants "+offer
			if stake_cents:status.text+="\nLeaving after play forfeits your wager"
			option(0,"Stake $%d"%(stake_cents*.01) if stake_cents else "Start match","accept",data.request)
			var action:Dictionary=choices[0].get_meta("action")
			action.merge(terms)
			option(1,"Decline","decline",data.request)
	elif machine.watching:
		status.text=note if note else "Leaving after play forfeits" if stake else "Watching live"
		if data.has("retry"):status.text+="   ·   Ask again in %ds"%int(data.retry)
		elif not data.get("busy"):
			option(0,"Offer $%d each"%(int(STAKES[stake])*.01) if stake else "Ask to play","ask")
			option(1,wager(),"stake")
			if channel.sku=="pool-table":option(2,RULE_LABELS[rules]+"   ↔","rules")
			elif channel.sku=="pinball" and not note:status.text+="   ·   One ball each, 90s"
	else:
		status.text=note if note else ("%d watching"%fans) if fans else ""

func close() -> void:
	if is_queued_for_deletion():return
	release_machine()
	queue_free()
	closed.emit()

func _exit_tree() -> void:
	release_machine()

func release_machine() -> void:
	if channel.get("lease") and is_instance_valid(host) and is_instance_valid(host.api) and host.api.is_inside_tree():
		host.api.post_json("/v1/parlor",channel.merged({"action":"leave"}),left.bind(weakref(host)))
		channel.erase("lease")

static func left(ok:bool,data:Dictionary,_code:int,reference:WeakRef) -> void:
	if ok and data.has("cashCents"):refresh_wallet(reference.get_ref(),data.cashCents)

static func refresh_wallet(game,cents:int) -> void:
	if not is_instance_valid(game) or not game.get("bootstrap") or not game.bootstrap.get("character"):return
	game.bootstrap.character.cashCents=cents
	if game.bootstrap.has("inventory"):game.bootstrap.inventory.cashCents=cents
