extends Control
## Only the selected position and scroll positions are local. A new board
## always comes from the company computer and clears any pending signature.
const UI=preload("res://scripts/atlas_ui.gd")
const TONES:={"common":Color("456779"),"uncommon":Color("197450"),"rare":Color("235bb4"),
	"epic":Color("7438ae"),"legendary":Color("965510")}
const STATS:={"stamina":"Fewer breaks","dexterity":"Faster tasks","charisma":"Smaller penalties","intelligence":"Easier role changes"}
const MATCH:={"sun":"stamina","wave":"dexterity","star":"charisma"}
const TRAITS:={"marathon":["Marathon","stamina","Breaks last 8 seconds instead of 15."],
	"quick":["Quick hands","dexterity","6% faster tasks except fixed restock and ice work."],
	"grace":["Grace under pressure","charisma","Removes an extra point from failure penalties."],
	"adapt":["Adaptability","intelligence","Full level in other jobs and first pick of open work."]}
var office
var board:Dictionary
var positions:Dictionary={}
var applicants:Dictionary={}
var selected:Dictionary
var offer:Dictionary
var details:Panel

class Badge:
	extends Control
	var symbol:String
	func _draw() -> void:
		var c:=size*.5
		var r:=c.x*.92
		var purple:=Color("7438ae")
		match symbol:
			"sun":
				draw_circle(c,r*.52,purple,true,-1.,true)
				for n in 8:
					var ray:=Vector2.UP.rotated(n*PI/4.)*r
					draw_line(c+ray*.66,c+ray,purple,2.,true)
			"star":
				var points:=PackedVector2Array()
				for n in 10:points.append(c+Vector2.UP.rotated(n*PI/5.)*r*(.48 if n%2 else 1.))
				draw_colored_polygon(points,purple)
			"wave":
				for line in [-.47,0.,.47]:
					var wave:=PackedVector2Array()
					for n in 17:wave.append(c+Vector2(n/8.-1.,line+sin(n*PI/8.)*.18)*r)
					draw_polyline(wave,purple,2.,true)

func _badge(parent:Control,at:Vector2,symbol:String,width:float) -> void:
	var b:=Badge.new()
	b.symbol=symbol
	b.mouse_filter=MOUSE_FILTER_IGNORE
	UI.place(parent,b,Rect2(at,Vector2.ONE*width))

func _key(job:Dictionary) -> String:
	return job.roleId+"_"+str(int(job.slotIndex))

func _position(job:Dictionary) -> String:
	var title:String="Host / busser" if job.roleId=="host-busser" else job.roleId.capitalize()
	return title+" "+str(int(job.slotIndex)+1)

func _column(x:float,width:float,count:int) -> Control:
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	UI.place(self,scroll,Rect2(x,76,width,494))
	var list:=Control.new()
	list.custom_minimum_size=Vector2(width-17,68*count)
	scroll.add_child(list)
	return list

func _row(list:Control,i:int,fn:Callable,title:String,subtitle:String,tone:Color,symbol:="") -> Button:
	var width:=list.custom_minimum_size.x
	var row:Button=office._button(list,Rect2(0,68*i,width,62),"",fn)
	row.tooltip_text=title+"   ·   "+subtitle
	office._label(row,Rect2(12,4,width-24,28),title,17,office.INK,780)
	if symbol:_badge(row,Vector2(12,34),symbol,19)
	var start:=36 if symbol else 12
	office._label(row,Rect2(start,29,width-start-7,29),subtitle,15,tone,720)
	return row

func setup(pc) -> void:
	office=pc
	board=office.state.hiring
	var active:bool=office.state.get("npcStaff",{}).get("enabled",false)
	var note:="Hires cover vacant jobs at posted wages." if active else "NPC staff is off. Turn it on under Crew to use hires."
	if board.inShift:note+=" Changes start next shift."
	office._label(self,Rect2(0,0,736,35),note,17,office.INK,650)
	office._label(self,Rect2(733,0,297,35),"New applicants at midnight ET",16,office.MID,630,office.RIGHT)
	for header in [["POSITIONS",0],["APPLICANTS",255],["CONTRACT",520]]:
		office._label(self,Rect2(header[1],37,245,34),header[0],16,office.MID,810)
	var jobs:=_column(0,248,board.slots.size())
	var people:=_column(255,255,board.candidates.size())
	for i in board.slots.size():
		var job:Dictionary=board.slots[i]
		var person:Dictionary=job.employee if job.employee else {}
		var title:=_position(job)
		if not job.available:title+="   ·   Inactive"
		var row:=_row(jobs,i,_select.bind(job,{}),title,person.get("name","No contract"),
			TONES.get(person.get("rarity"),office.MID),person.get("symbol",""))
		var key:=_key(job)
		row.name="Seat_"+key
		positions[key]=row
		if key==office.hiring_slot:selected=job
	if not selected:selected=board.slots[0]
	for i in board.candidates.size():
		var person:Dictionary=board.candidates[i]
		var label:String=person.rarity.capitalize()+"   ·   "+office._money(person.feeCents)
		var row:=_row(people,i,_choose.bind(person),person.name,label,TONES[person.rarity],person.get("symbol",""))
		row.name="Offer_"+person.id
		applicants[person.id]=row
	if not board.candidates:
		office._label(self,Rect2(255,87,248,48),"No applicants left today.",16,office.MID)
	_select(selected,{})
	jobs.get_parent().ensure_control_visible.call_deferred(positions[office.hiring_slot])

func _choose(candidate:Dictionary) -> void:
	_select(selected,candidate)

func _select(job:Dictionary,candidate:Dictionary) -> void:
	if office.busy:return
	office.pending.clear()
	office.hiring_slot=_key(job)
	selected=job
	offer=candidate
	if not offer and not job.employee and board.candidates:offer=board.candidates[0]
	for key in positions:_highlight(positions[key],key==office.hiring_slot)
	for id in applicants:_highlight(applicants[id],id==offer.get("id"))
	if is_instance_valid(details):
		remove_child(details)
		details.queue_free()
	details=office._panel(self,Rect2(520,76,510,490),office.PALE,19)
	details.name="Contract"
	if not offer and not job.employee:
		office._label(details,Rect2(22,28,454,33),"New applicants arrive at midnight ET.",19)
		return
	var person:Dictionary=offer if offer else job.employee
	var tone:Color=TONES[person.rarity]
	office._label(details,Rect2(21,12,302,43),person.name,24,office.INK,820)
	var chip:Panel=office._panel(details,Rect2(324,17,166,32),tone,11)
	office._label(chip,Rect2(0,0,166,32),"%s  ·  Lv %d"%[person.rarity.capitalize(),person.level],16,office.WHITE,770,office.CENTER)
	var title:=_position(job)
	if offer and job.employee:title+="   ·   Replaces "+str(job.employee.name)
	elif not offer:title+="   ·   Under contract"
	office._label(details,Rect2(21,54,472,33),title,17,office.MID,680)
	_stats(person,tone)
	_bonus(person,tone)
	_action(person)

func _highlight(row:Button,active:bool) -> void:
	UI.skin(row,office.MINT if active else office.PALE,office.SEA if active else Color.TRANSPARENT,Color("d4efe8"),12)

func _stats(person:Dictionary,tone:Color) -> void:
	var y:=97
	for key in STATS:
		var value:=int(person[key])
		office._label(details,Rect2(21,y,112,33),key.capitalize(),17,office.INK,735)
		for i in 10:
			UI.block(details,Rect2(138+9*i,y+10,7,14),tone if i<value else Color("c0d5df"))
		var amount:=str(value)
		if offer and selected.employee:
			var diff:=value-int(selected.employee[key])
			if diff:amount+=" (%+d)"%diff
		office._label(details,Rect2(239,y,84,33),amount,17,tone,790)
		office._label(details,Rect2(312,y,187,33),STATS[key],16,office.MID,620)
		y+=38

func _bonus(person:Dictionary,tone:Color) -> void:
	var panel:Panel=office._panel(details,Rect2(18,256,474,79),office.WHITE,13)
	var title:="Base skills"
	var line:="Epic partners and legendary talents can go above 10."
	var start:=14
	if person.has("symbol"):
		var symbol:String=person.symbol
		_badge(panel,Vector2(15,12),symbol,25)
		start=50
		var match_found:=false
		for job in board.slots:
			if job.available and _key(job)!=office.hiring_slot and job.employee and job.employee.get("symbol")==symbol:
				match_found=true
		title=symbol.capitalize()+"   ·   +2 "+MATCH[symbol]+" each"
		line="Match available. Both must work on the same shift." if match_found else "Pair two "+symbol.capitalize()+" hires on duty to activate the bonus."
	elif person.has("legend"):
		var talent:Array=TRAITS[person.legend]
		title=talent[0]+"   ·   +4 "+talent[1]
		line=talent[2]
	office._label(panel,Rect2(start,7,460-start,33),title,18,tone,790)
	office._label(panel,Rect2(14,40,448,30),line,16,office.MID,630)

func _action(person:Dictionary) -> void:
	var label:="Dismiss "+str(person.name)
	var rule:="Dismissal ends this contract without a refund."
	if offer:
		label=("Replace" if selected.employee else "Hire")+"   ·   "+office._money(person.feeCents)
		rule="One-time signing fee from the treasury."
	if selected.has("thisShift"):rule="This shift   ·   "+str(selected.thisShift if selected.thisShift else "Relief staff")
	office._label(details,Rect2(21,342,468,35),rule,17,office.INK,650)
	var button:Button=office._button(details,Rect2(21,393,468,64),label,_sign,office.SEA if offer else office.RED,office.WHITE,19)
	button.name="SignContract"
	var error:=""
	if not board.canEdit:error="Only owners and managers with Purchasing access can change contracts."
	elif offer and not selected.available:error="Restore access to the bar before hiring for this job."
	elif offer and person.feeCents>office.state.summary.treasuryCents:error="The treasury cannot cover this signing fee."
	button.disabled=not error.is_empty()
	if error:office._notice(error,true)
	elif person.has("legend"):office._notice("Legendary talents work without a partner. Bonuses can raise a skill above 10.")
	elif selected.employee and offer:office._notice("Changes in parentheses compare base skills. Select the position again to review or dismiss the current hire.")
	elif offer:office._notice("Choose a position and an applicant. Base skills are rated from 1 to 10.")
	else:office._notice("Choose an applicant to compare skills or replace this employee.")

func _sign() -> void:
	if office.busy or office.suspended:return
	var button:=details.get_node("SignContract") as Button
	if button.disabled:return
	if office.pending.get("button")!=button:
		office.pending={"button":button,"text":button.text,"contract":true}
		button.text="Confirm   ·   "+button.text
		office._notice("Pay the signing fee now. Replacing an employee ends their contract." if offer else "End this contract without a refund. Press Escape to cancel.",true)
		return
	button.text=office.pending.text
	office.pending.clear()
	var payload:={"roleId":selected.roleId,"slotIndex":int(selected.slotIndex),"revision":selected.revision}
	var message:String=_position(selected)+"   ·   "
	if offer:
		payload.merge({"candidateId":offer.id,"feeCents":int(offer.feeCents)})
		message+=offer.name+" signed for "+office._money(offer.feeCents)+"."
	else:message+=selected.employee.name+" dismissed."
	if board.inShift:message+=" Effective next shift."
	office._request("hireEmployee" if offer else "dismissEmployee",payload,message)
