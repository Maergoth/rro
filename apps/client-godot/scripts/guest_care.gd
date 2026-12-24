extends Control
## Every row is backed by this shift. Server receipts, never button presses,
## authorize a recovery, move a coworker or create a cleaning ticket.
const UI=preload("res://scripts/atlas_ui.gd")
const INK:=Color("103e5d")
const SEA:=Color("007c84")
const MID:=Color("45657b")
const PALE:=Color("e4f4f7")
const MINT:=Color("c8f5df")
const PAPER:=Color("fcfeff")
const GOLD:=Color("ffd382")
const RUST:=Color("a14724")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const STAT_NAMES:=["stamina","dexterity","charisma","intelligence"]
const SKILL_HINTS:=["Longer shifts between breaks","Faster work at each station","Smaller penalties for mistakes","Easier coverage of other jobs"]
const SYMBOLS:={"sun":"stamina","wave":"dexterity","star":"charisma"}
const SPECIALTIES:={"marathon":"stamina","quick":"dexterity","grace":"charisma","adapt":"intelligence"}
const TALENTS:={"marathon":"8-second breaks","quick":"6% faster work","grace":"1 less point lost on a miss","adapt":"First choice of cover work"}
const TABS:=["Tables","NPC crew","Walkthrough","Reviews"]
const ROLES:={"server":"Server","chef":"Chef","cook":"Cook","host-busser":"Host / Busser","dishwasher":"Dishwasher","manager":"Manager","bartender":"Bartender"}
const PHASES:={"host-busser-reset-sequence":"Waiting to sit","server-contextual-greeting":"Greeting",
	"server-beverage-discovery":"Drinks","server-seat-order":"Taking the order","cook-knife-prep":"In prep",
	"cook-heat-control":"On the grill","chef-plate-inspection":"At the pass","server-delivery-seat-match":"Ready to run",
	"server-two-bite-check":"First bites","server-dessert-check-read":"Finishing up","server-split-payment":"Payment",
	"awaiting-delivery":"Waiting for food","last-request":"Last request"}

var game
var card:Panel
var pane:Control
var rows:VBoxContainer
var scroll:ScrollContainer
var tabs:Array[Button]=[]
var message:Label
var section:=0
var floor_data:Dictionary={}
var focus_id:=""
var current:Dictionary={}
var roster:={}
var entries:={}
var version:=""
var selection_key:=""
var command:=""
var pending:=""
var selected:Dictionary={}
var options:Dictionary={}
var actions:Dictionary={}
var confirm:Button
var explanation:Label
var elapsed:Label
var visiting:=""
var pending_party:=""
var visit_until:=0
var feedback:=""
var now:=0

func tile(parent:Control,r:Rect2,tone:Color,radius:=24) -> Panel:
	var item:=Panel.new()
	item.mouse_filter=MOUSE_FILTER_IGNORE
	item.add_theme_stylebox_override("panel",UI.box(tone,Color.TRANSPARENT,radius))
	UI.place(parent,item,r)
	return item

func button(parent:Control,r:Rect2,label:String,fn:Callable,tone:=SEA,pt:=18) -> Button:
	var b:=UI.button(parent,r,label,fn,pt)
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_disabled_color"]:
		b.add_theme_color_override(key,INK if tone in [GOLD,PALE,MINT] else PAPER)
	UI.skin(b,tone,tone,tone.lightened(.09),20)
	return b

func note(r:Rect2,caption:String,color:=MID,pt:=18) -> Label:
	var label:=UI.text(pane,r,caption,pt,color,650)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	return label

func setup(host) -> void:
	game=host
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.block(self,Rect2(0,0,1600,900),Color("082a49b0"))
	card=tile(self,Rect2(194,84,1212,732),PAPER,42)
	UI.back_button(card,Rect2(38,28,191,54),close,"Back to floor")
	UI.mark(card,"manager",251,27,56,SEA)
	UI.text(card,Rect2(321,20,640,67),"Manager desk",38,INK,860,HORIZONTAL_ALIGNMENT_LEFT,true)
	for i in TABS.size():
		tabs.append(button(card,Rect2(38+i*286,105,274,53),TABS[i],open_tab.bind(i)))
	tile(card,Rect2(38,181,358,461),PALE)
	scroll=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(card,scroll,Rect2(48,191,339,441))
	rows=VBoxContainer.new()
	rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation",7)
	scroll.add_child(rows)
	pane=Control.new()
	UI.place(card,pane,Rect2(422,181,752,461))
	tile(card,Rect2(38,661,1136,48),INK,22)
	message=UI.text(card,Rect2(55,663,1103,44),"",17,PAPER,680,CENTER)
	game.send_movement(Vector2.ZERO)
	game.current_floor.visits_blocked=true
	game.current_floor.set_process(false)
	refresh()

func open_tab(i:int) -> void:
	if command or i==section:return
	section=i
	focus_id=""
	feedback=""
	scroll.scroll_vertical=0
	refresh()

func focus(key:String) -> void:
	if command or key==focus_id:return
	focus_id=key
	feedback=""
	refresh()
	if entries.has(key):scroll.ensure_control_visible(entries[key][0])

func duration(p:Dictionary) -> String:
	var seconds:=maxi(0,floori((now-int(p.get("admittedAt",now)))/1000.))
	return "%d:%02d"%[floori(seconds/60.),seconds%60]

func phase(p:Dictionary) -> String:
	return PHASES.get(p.get("servicePhase",""),str(p.get("state","Seated")).capitalize())

func name_of(p:Dictionary) -> String:
	return str(p.tableLabel) if p.get("tableLabel") else "At the door"

func area_status(area:Dictionary) -> String:
	if area.inUse:return "In use"
	if area.taskId:return "Cleaning queued"
	if area.uses==0:return "Clean"
	return "Needs a wipe" if area.get("loss",0) else "Light soil"

func refresh() -> void:
	var snapshot:Dictionary=game.latest_snapshot
	now=int(snapshot.get("serverTime",0))
	floor_data=snapshot.get("managerFloor",{})
	var parties:Array=snapshot.get("parties",[])
	var crew:Array=floor_data.get("staff",[])
	var areas:Array=floor_data.get("areas",[])
	var reviews:Array=floor_data.get("reviews",[])
	var affected:=parties.filter(func(p):return p.get("recovery",{}).get("eligible",false))
	var active:Array=affected+parties.filter(func(p):return not p.get("recovery",{}).get("eligible",false))
	var counts:=[parties.size(),crew.size(),areas.filter(func(a):return a.uses>0).size(),reviews.size()]
	var report:Dictionary=floor_data.get("visit",{}) if floor_data.get("visit") else {}
	if visiting and report.get("partyId")==visiting:
		visiting=""
		feedback="Table visit complete."
	if visiting and not parties.any(func(p):return p.id==visiting):
		visiting=""
		feedback="The party has left."
	if visiting and now>visit_until:
		visiting=""
		feedback="The check has expired. Visit again if needed."
	for i in tabs.size():
		var chosen:=i==section
		var tint:=SEA if chosen else PALE
		UI.skin(tabs[i],tint,tint,tint.lightened(.07),24)
		for k in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
			tabs[i].add_theme_color_override(k,PAPER if chosen else INK)
		tabs[i].text=TABS[i]+("   ·   %d"%counts[i] if counts[i] else "")
	var sources:Array=[active,crew,areas,reviews][section]
	var items:={}
	for i in sources.size():
		var row:Dictionary=sources[i]
		var key:=str(row.get(["id","slot","station","partyId"][section],str(row.get("label",""))+"/"+str(row.get("rating",""))+"/"+str(i)))
		items[key]=row
	# Keep the selection stable even when another table needs help.
	if not items.has(focus_id):focus_id="" if items.is_empty() else items.keys()[0]
	current=items.get(focus_id,{})
	if roster.keys()!=items.keys():
		roster=items
		rebuild_list()
	refresh_list(items)
	var jobs:={}
	for t in snapshot.get("tasks",[]):
		if t.get("state")=="open" and ROLES.has(t.ownerRoleId):jobs[t.ownerRoleId]=int(jobs.get(t.ownerRoleId,0))+1
	if snapshot.has("bar"):
		jobs.bartender=snapshot.bar.get("tickets",[]).filter(func(ticket):return not ticket.get("claimedByCharacterId")).size()
	var rec:Dictionary=current.get("recovery",{})
	var signature:=str(section,focus_id,rec)
	if signature!=selection_key:
		selected={}
		selection_key=signature
	var issue:String=floor_data.get("issues",{}).get(focus_id,"")
	var observation:String=report.get("message","") if report.get("partyId")==focus_id else ""
	var status:Variant=[str(current.get("servicePhase",""),current.get("state",""),current.get("tableLabel",""),issue,observation,visiting),str(current,jobs),str(current),str(current)][section]
	var next_version:=str(signature,status,command)
	if version!=next_version:
		version=next_version
		for child in pane.get_children():
			child.hide()
			child.queue_free()
		options.clear()
		actions.clear()
		elapsed=null
		if current.is_empty():
			var empty:String=["No guests on the floor","No NPCs are clocked in","No stations to inspect","No reviews yet"][section]
			UI.mark(pane,["guest","crew","dishwasher","chat"][section],333,104,86,SEA)
			UI.text(pane,Rect2(0,216,752,70),empty,28,INK,800,CENTER,true)
		elif section==0:guest(issue,observation)
		elif section==1:staff(jobs)
		elif section==2:walkthrough()
		else:review()
	if is_instance_valid(elapsed):elapsed.text="At restaurant   "+duration(current)
	var hints:=[("%d parties need help"%affected.size()) if affected.size()>1 else "One party needs help" if affected.size()==1 else "No guests need a recovery offer.",
		"Select a coworker to compare the open work at each station.",
		"Check unused stations before closing. Active cleaning appears in the crew’s queue.",
		"Final reviews appear once each party leaves."]
	message.text="Waiting for the floor…" if command else feedback if feedback else hints[section]

func rebuild_list() -> void:
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	entries.clear()
	for key in roster:
		var b:=button(rows,Rect2(0,0,318,79),"",focus.bind(key),PAPER)
		b.custom_minimum_size=Vector2(310,79)
		var first:=UI.text(b,Rect2(16,6,220,34),"",19,INK,810)
		var right:=UI.text(b,Rect2(236,6,76,34),"",16,SEA,790,HORIZONTAL_ALIGNMENT_RIGHT)
		var second:=UI.text(b,Rect2(16,39,300,32),"",16,MID,650)
		entries[key]=[b,first,right,second]
	if roster.is_empty():UI.text(rows,Rect2(0,0,306,64),"Nothing here yet",19,MID,680,CENTER)

func refresh_list(items:Dictionary) -> void:
	for key in items:
		var row:Dictionary=items[key]
		var nodes:Array=entries[key]
		var active:bool=focus_id==key
		UI.skin(nodes[0],MINT if active else PAPER,SEA if active else PAPER,Color("d8f8ed"),19)
		var alert:=false
		match section:
			0:
				alert=row.get("recovery",{}).get("eligible",false)
				nodes[1].text=name_of(row)+"   ·   %d %s"%[row.size,"guest" if row.size==1 else "guests"]
				nodes[2].text=duration(row)
				nodes[3].text=("Needs help   ·   " if alert else "")+phase(row)
			1:
				nodes[1].text=row.name
				nodes[2].text="Lv %d"%row.level
				nodes[3].text=ROLES.get(row.roleId,row.roleId)+("   ·   On break" if row.get("onBreak") else "   ·   Seating guests" if row.get("leading") else "   ·   Serving" if row.get("carrying",false) else "   ·   On grill" if row.busy else "   ·   Can move")
			2:
				nodes[1].text=row.label
				nodes[2].text="−%d"%row.loss if row.get("loss",0) else ""
				nodes[3].text=area_status(row)
				alert=row.uses>0 and not row.taskId
			3:
				nodes[1].text=row.label
				nodes[2].text="%.1f / 5"%row.rating
				nodes[3].text=row.summary
		nodes[3].add_theme_color_override("font_color",RUST if alert else MID)

func guest(issue:String,observation:String) -> void:
	var rec:Dictionary=current.get("recovery",{})
	UI.text(pane,Rect2(0,0,511,53),"%s   ·   %s"%[name_of(current),phase(current)],26,INK,830)
	elapsed=UI.text(pane,Rect2(0,50,485,38),"",18,MID,710)
	var checking:bool=visiting==current.id
	actions.visit=button(pane,Rect2(528,8,223,58),"Walking over…" if checking else "Check on guests",visit)
	actions.visit.disabled=not command.is_empty() or not visiting.is_empty() or not current.get("tableObjectId")
	if not current.get("tableObjectId"):actions.visit.text="Awaiting a table"
	var eligible:bool=rec.get("eligible",false)
	var concern:=str(rec.get("dimension","")).capitalize()
	var loss:=int(rec.get("loss",0))
	if not issue:issue=rec.get("complaint","")
	var report:=observation if observation else issue
	if not report:report="The guests are waiting to be seated." if not current.get("tableObjectId") else "Visit this table to hear how service is going."
	tile(pane,Rect2(0,99,752,90),Color("fff1d8") if eligible else PALE,19)
	var heading:="From the table" if observation else "Biggest issue" if issue else "Guest feedback"
	UI.text(pane,Rect2(18,103,440,32),heading,17,INK,810)
	if loss:UI.text(pane,Rect2(430,103,303,32),"%s   −%d"%[concern,loss],17,RUST,800,HORIZONTAL_ALIGNMENT_RIGHT)
	note(Rect2(18,132,716,49),report,INK,17).tooltip_text=report
	if not eligible:
		var recovered:=int(rec.get("recovered",0))
		var result:="Restored %d points in %s."%[recovered,concern.to_lower()] if recovered else "No recovery needed"
		UI.mark(pane,"check",345,257,62,SEA)
		UI.text(pane,Rect2(0,330,752,49),result,24,INK,800,CENTER)
		return
	UI.text(pane,Rect2(0,199,749,38),"One offer can restore up to half the remaining loss.",18,MID,690)
	var best:=0
	for offer in rec.options:
		var x:=options.size()*254
		var b:=button(pane,Rect2(x,247,244,104),"",preview.bind(offer),PALE)
		options[offer.id]=b
		var amount:=int(offer.offset)
		var gain:="Restore %d"%amount
		var weaker:=amount<=best
		if weaker:gain="Same benefit"
		elif not offer.affordable:gain="Check locked" if rec.get("checkLocked",false) else "Insufficient funds"
		b.disabled=weaker or not offer.affordable or not command.is_empty()
		best=maxi(best,amount)
		var value:="Free" if not offer.costCents else "$%.2f"%(offer.costCents/100.)
		UI.text(b,Rect2(5,8,234,37),offer.label,19,INK,810,CENTER)
		UI.text(b,Rect2(3,47,238,40),value+"   ·   "+gain,16,MID if b.disabled else SEA,720,CENTER)
	explanation=note(Rect2(0,363,427,91),"Choose an offer to see how much it helps.",SEA)
	confirm=button(pane,Rect2(447,376,305,64),"Choose an offer",send,SEA,19)
	confirm.disabled=true
	if not selected.is_empty() and not command:preview(selected)

func preview(offer:Dictionary) -> void:
	if command:return
	selected=offer
	for key in options:
		var active:bool=key==offer.id
		UI.skin(options[key],MINT if active else PALE,SEA if active else PALE,Color("caefea"),20)
	var rec:Dictionary=current.recovery
	explanation.text="%s loss drops from %d to %d. The original mistake stays on the review."%[str(rec.dimension).capitalize(),rec.loss,rec.loss-offer.offset]
	confirm.disabled=false
	confirm.text="Confirm apology" if not offer.costCents else "Spend $%.2f from house"%(offer.costCents/100.)

func staff(jobs:Dictionary) -> void:
	UI.mark(pane,current.roleId,5,5,72,SEA)
	UI.text(pane,Rect2(95,0,320,43),current.name,26,INK,820)
	var badge:=str(current.get("rarity","")).capitalize()
	var bonus:=""
	var shade:=MID
	if current.get("symbol"):
		shade=Color("7343a5")
		badge+="   ·   "+str(current.symbol).capitalize()
		if current.get("bonusActive"):
			bonus=SYMBOLS[current.symbol]
			badge+="   +2 "+bonus
		else:badge+="   ·   No match"
	elif current.get("legend"):
		shade=Color("945607")
		bonus=SPECIALTIES[current.legend]
		badge+="   ·   "+str(current.legend).capitalize()+"   +4 "+bonus
	UI.text(pane,Rect2(420,2,328,40),badge,17,shade,810,HORIZONTAL_ALIGNMENT_RIGHT)
	UI.text(pane,Rect2(95,41,650,35),"Level %d    ·    Working as %s    ·    Home job is %s"%[current.level,ROLES[current.roleId],ROLES[current.homeRoleId]],17,MID,680)
	if current.has("stamina"):
		tile(pane,Rect2(0,81,752,43),PALE,15)
		for i in STAT_NAMES.size():
			var key:String=STAT_NAMES[i]
			var stat:=UI.text(pane,Rect2(i*188,82,188,41),"%s  %d"%[key.capitalize(),current[key]],17,shade if key==bonus else INK,790,CENTER)
			stat.mouse_filter=MOUSE_FILTER_PASS
			stat.tooltip_text=SKILL_HINTS[i]
	var wait_message:="Wait for this worker to put down the tray." if current.get("carrying",false) else "This cook needs to finish a pan before changing stations."
	if current.get("leading"):wait_message="Wait for this worker to seat the party."
	if current.get("onBreak"):wait_message="On break. Assign a new job when they return."
	var cover:="Covers other jobs at level %d."%int(current.get("coverLevel",current.level))
	if current.has("homeLevel"):cover+=" Returns to level %d at their home job."%current.homeLevel
	if current.get("legend"):cover+="   ·   "+TALENTS[current.legend]
	note(Rect2(2,125,747,46),wait_message if current.busy else cover,RUST if current.busy else MID,17)
	var targets:=["server","chef","cook","host-busser","dishwasher"]
	if jobs.has("bartender"):targets.append("bartender")
	if not targets.has(current.homeRoleId):targets.append(current.homeRoleId)
	for i in targets.size():
		var role:String=targets[i]
		var home:bool=role==current.homeRoleId
		var here:bool=role==current.roleId
		var b:=button(pane,Rect2((i%2)*383,174+floori(i/2.)*97,368,84),"",assign.bind(role),MINT if here else PALE)
		actions[role]=b
		b.disabled=here or current.busy or not command.is_empty()
		UI.mark(b,role,15,18,47,SEA)
		UI.text(b,Rect2(74,8,282,35),ROLES[role]+("   ·   Home" if home else ""),19,INK,800)
		var n:=int(jobs.get(role,0))
		UI.text(b,Rect2(74,42,280,30),("Current job   ·   " if here else "")+"%d open %s"%[n,"ticket" if n==1 else "tickets"],16,MID,680)

func walkthrough() -> void:
	UI.mark(pane,"dishwasher",4,3,68,SEA)
	UI.text(pane,Rect2(89,0,644,44),current.label,27,INK,820)
	UI.text(pane,Rect2(90,44,649,37),area_status(current),18,MID,740)
	tile(pane,Rect2(0,112,752,140),PALE)
	var loss:=int(current.get("loss",0))
	var mess:=str(current.get("mess","")) if current.uses>0 else "Clean"
	if current.uses>0 and not loss:mess="Light soil" if not mess else "Light soil   ·   "+mess
	UI.text(pane,Rect2(21,126,702,54),mess,25,INK,800)
	UI.text(pane,Rect2(21,181,702,48),"Sanitation   −%d"%loss if loss else "No sanitation loss",20,RUST if loss else SEA,780)
	var queued:bool=not str(current.taskId).is_empty()
	var text:="Request a wipe to add a cleaning ticket for the crew."
	if current.inUse:text="Wait until the station is free."
	elif queued:text="A wipe is already on the crew’s list."
	elif current.uses==0:text="This area is ready. There’s nothing to do here."
	note(Rect2(2,280,747,67),text)
	actions.inspect=button(pane,Rect2(0,369,752,66),"Wipe requested" if queued else "Request a wipe",inspect)
	actions.inspect.disabled=current.uses<=0 or current.inUse or queued or not command.is_empty()

func review() -> void:
	UI.text(pane,Rect2(0,2,752,60),str(current.label)+"   ·   Final review",27,INK,810)
	UI.text(pane,Rect2(0,76,752,73),"%.1f / 5"%current.rating,40,SEA,850)
	note(Rect2(0,165,741,253),str(current.summary),INK,21)

func send() -> void:
	if selected.is_empty() or command or not current.recovery.eligible:return
	dispatch("recover",{"partyId":current.id,"choice":selected.id,
		"preview":{"dimension":current.recovery.dimension,"offset":selected.offset,"costCents":selected.costCents}})

func visit() -> void:
	dispatch("visit",{"partyId":current.id})

func inspect() -> void:
	dispatch("inspect",{"station":current.station})

func assign(job:String) -> void:
	dispatch("assign",{"slot":current.slot,"roleId":job})

func dispatch(action:String,payload:Dictionary) -> void:
	if command:return
	pending=action
	pending_party=payload.get("partyId","")
	command=game.realtime.send_command("manager."+action,game.current_shift_id,payload)
	refresh()

func acknowledge(result:Dictionary) -> void:
	command=""
	if pending=="visit":
		visiting=pending_party
		visit_until=now+30000
	feedback=result.get("message",{"visit":"Walking to the table…","recover":"Offer accepted.","inspect":"Wipe requested.","assign":"Assignment updated."}.get(pending,""))
	pending=""
	selected={}
	refresh()

func reject_offer(reason:String) -> void:
	command=""
	pending=""
	feedback=reason
	selected={}
	refresh()

func close() -> void:
	if is_instance_valid(game.current_floor):
		game.current_floor.set_process(true)
		game.current_floor.visits_blocked=false
	game.care_window=null
	hide()
	queue_free()
