extends Control
## The floor plan and roster show the same draft. Only Save changes publishes it.
const UI=preload("res://scripts/atlas_ui.gd")
const HostFloor=preload("res://scripts/host_floor.gd")
const SectionColors=preload("res://scripts/section_colors.gd")
const GUIDANCE:="Anyone can greet guests in any section. The server who greets the table gets the tip."
var office
var sections:Dictionary
var edits:Dictionary
var rows:Dictionary={}
var original:Dictionary={}
var active:=""
var plan:HostFloor
var mode:Label
var hint:Label
var save:Button
var discard:Button
var reset:Button

func _count(amount:int,unit:String) -> String:
	return "%d %s%s"%[amount,unit,"" if amount==1 else "s"]

func setup(pc,changes:Dictionary) -> void:
	office=pc
	edits=changes
	office._notice(GUIDANCE)
	if not office.state.get("sections") or office.state.sections.tables.is_empty():
		var on_shift:bool=office.state.get("sections")!=null
		office._label(self,Rect2(0,20,990,46),"No dining tables" if on_shift else "No active shift",25,office.INK,830)
		office._label(self,Rect2(0,72,990,44),"The computer groups nearby tables by seat count when servers are on duty.",19,office.MID)
		return
	sections=office.state.sections
	var total:=0
	for t in sections.tables:
		original[t.tableObjectId]=t.serverId
		total+=int(t.seats)
	var count:int=sections.servers.size()
	var badge:=office._panel(self,Rect2(0,2,148,40),office.PALE,12) as Panel
	mode=office._label(badge,Rect2(0,0,148,40),"",17,office.SEA,820,HORIZONTAL_ALIGNMENT_CENTER)
	var stats:="   ·   ".join([_count(sections.tables.size(),"table"),_count(total,"seat"),_count(count,"server")])
	office._label(self,Rect2(166,0,490,44),stats,20,office.INK,780)
	var target:="No servers on duty"
	if count:
		var average:=float(total)/count
		var seats:=_count(roundi(average),"seat") if total%count==0 else "%.1f seats"%average
		target="Target   ·   %s per server"%seats
	office._label(self,Rect2(676,0,354,44),target,19,office.SEA,760)
	plan=HostFloor.new()
	plan.sections_mode=true
	UI.place(self,plan,Rect2(0,58,654,454))
	plan.setup(null,{"hostStand":{"tables":[],"floorTables":sections.tables},"layout":sections.layout},true)
	plan.table_selected.connect(_table_selected)
	hint=office._label(self,Rect2(0,525,1030,50),"",18,office.MID,670)
	if not count:
		mode.text="Unassigned"
		hint.text="Tables will be assigned automatically when servers clock in."
		return
	# Keep table numbers readable without relying on the swatches. A large
	# dining room with only two servers can have 25 tables in each section.
	var lines:=clampi(ceili(float(sections.tables.size())/(count*7)),1,16)
	var stride:=106+(lines-1)*34
	var list:Control=office._scroll(Rect2(676,58,354,454),330,count*stride-6)
	for i in count:
		var server:Dictionary=sections.servers[i]
		var r:=Rect2(0,i*stride,330,stride-6)
		var card:Control
		if sections.canEdit:card=office._button(list,r,"",_choose.bind(server.id))
		else:card=office._panel(list,r,office.PALE,12)
		card.name="Server"+str(i)
		UI.block(card,Rect2(12,11,10,stride-28),SectionColors.section_color(server.sectionIndex))
		var mine:bool=server.id==office.game.bootstrap.get("character",{}).get("id")
		var title:String=("You   ·   " if mine else "")+server.name+("   ·   NPC" if server.npc else "")
		office._label(card,Rect2(35,4,280,28),title,19,office.INK,810)
		if mine:list.get_parent().call_deferred("ensure_control_visible",card)
		var stats_label:Label=office._label(card,Rect2(35,33,280,28),"",16,office.INK,730)
		var names:Label=office._label(card,Rect2(35,60,280,stride-72),"",16,office.MID,630)
		names.add_theme_constant_override("line_spacing",1)
		names.vertical_alignment=VERTICAL_ALIGNMENT_TOP
		names.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		names.max_lines_visible=lines
		rows[server.id]={"server":server,"card":card,"stats":stats_label,"names":names}
	if sections.canEdit:
		hint.size.x=520
		discard=office._button(self,Rect2(536,525,119,50),"Discard",_discard)
		reset=office._button(self,Rect2(676,525,164,50),"Reset to auto",_reset)
		reset.disabled=not sections.manual
		save=office._button(self,Rect2(850,525,180,50),"Save changes",_save,office.SEA,office.WHITE)
	_refresh()

func _choose(id:String) -> void:
	if office.busy:return
	active="" if active==id else id
	plan.select("")
	_refresh()

func _table_selected(ids:Array) -> void:
	if not ids or office.busy:return
	var id:String=ids[0]
	if active and sections.canEdit:
		if original[id]==active:edits.erase(id)
		else:edits[id]=active
		_refresh()
	var table:Dictionary=plan.tables[id]
	hint.text="%s   ·   %s   ·   %s"%[table.label,_count(table.seats,"seat"),table.serverName if table.serverName else "Unassigned"]

func _refresh() -> void:
	for row in rows.values():
		row.seats=0
		row.labels=[]
	for id in original:
		var row:Dictionary=rows.get(edits.get(id,original[id]),{})
		if not row:continue
		var table:Dictionary=plan.tables[id]
		table.sectionIndex=int(row.server.sectionIndex)
		table.serverName=row.server.name
		row.seats+=table.seats
		row.labels.append(table.label)
	for row in rows.values():
		row.stats.text=_count(row.seats,"seat")+"   ·   "+_count(row.labels.size(),"table")
		row.names.text=", ".join(row.labels) if row.labels else "No tables"
		row.card.tooltip_text=row.server.name+"   ·   "+row.names.text
		if sections.canEdit:
			var chosen:bool=row.server.id==active
			UI.skin(row.card,office.MINT if chosen else office.PALE,office.SEA if chosen else Color.TRANSPARENT,Color("c9e8e4"),12)
	mode.text="Unsaved" if edits else "Manual" if sections.manual else "Automatic"
	plan.queue_redraw()
	if sections.canEdit:
		hint.text="Click tables to assign to "+rows[active].server.name if active else "Choose a server, then click tables on the map."
		save.disabled=edits.is_empty()
		discard.disabled=edits.is_empty()
		reset.text="Reset to auto"
		office._notice(GUIDANCE)
	else:hint.text="Select a table to see its server. Managers and owners can change assignments."

func _discard() -> void:
	if office.busy:return
	edits.clear()
	_choose("")

func _save() -> void:
	if not sections.canEdit or not edits:return
	var assignments:=[]
	for id in original:
		assignments.append({"tableObjectId":id,"serverId":edits.get(id,original[id])})
	office._request("assignSections",{"shiftId":sections.shiftId,"version":sections.version,"assignments":assignments},"Table assignments saved for this shift.")

func _reset() -> void:
	if office.busy or not sections.canEdit or not sections.manual:return
	if reset.text=="Reset to auto":
		reset.text="Confirm reset"
		office._notice("Click again to replace the manual assignments and discard unsaved changes.",true)
		return
	office._request("resetSections",{"shiftId":sections.shiftId,"version":sections.version},"Automatic table assignments restored.")
