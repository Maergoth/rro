extends Control
## The host stand and POS share a plan. Numbers belong to the server's seating
## plan, even when a pair of tables has been pushed together for one party.
signal table_selected(ids:Array)
const UI=preload("res://scripts/atlas_ui.gd")
const DiningTables=preload("res://scripts/dining_tables.gd")
const SectionColors=preload("res://scripts/section_colors.gd")
const INK:=Color("102b39")
const BAR:=Color("753f39")
const LINE:=Color("7296a1")
const PAPER:=Color("edf6ee")
enum State { EMPTY, SAT, BLOCKED, WIPE, HELD }
const STATES:=["Empty","Sat","Blocked","Wipe","Held"]
const WALLS:={"north":[Vector2.ZERO,Vector2.RIGHT],"south":[Vector2.DOWN,Vector2.ONE],
	"west":[Vector2.ZERO,Vector2.DOWN],"east":[Vector2.RIGHT,Vector2.ONE]}
var tables:Dictionary={}
var fixtures:Array[Dictionary]=[]
var groups:Dictionary={}
var layout:Dictionary={}
var weight:=UI.font(820)
var body:=UI.font(680)
var origin:Vector2
var scale_px:float
var available:=0
var sections_mode:=false
var single_selection:=false
var selected:=""
var hovered:=""
var highlight:Control
var _hitboxes:Dictionary={}
var level:=0
var floors:HBoxContainer

# Keep the same floor numbers on the stand, the POS and the escort chart.
static func floor_tabs(panel:Control,count:int,change:Callable) -> HBoxContainer:
	if count<=1:return null
	var bar:=HBoxContainer.new()
	panel.add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left=6.
	bar.offset_right=-6.
	bar.offset_top=4.
	bar.offset_bottom=36.
	for i in count:
		var button:=Button.new()
		bar.add_child(button)
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		button.text="Floor %d"%(i+1) if count<=4 else "F%d"%(i+1)
		button.add_theme_font_override("font",UI.font(720))
		button.add_theme_font_size_override("font_size",15)
		button.focus_mode=Control.FOCUS_NONE
		button.toggle_mode=true
		UI.skin(button,Color("193649"),Color("335e6a"),Color("12726f"),7)
		button.pressed.connect(change.bind(i))
	return bar

static func mark_floor(bar:HBoxContainer,index:int) -> void:
	if bar:
		for button in bar.get_children():button.set_pressed_no_signal(button.get_index()==index)

func show_level(index:int) -> void:
	level=index
	_hitboxes.clear()
	_hover("")
	mark_floor(floors,index)
	if selected and tables[selected].get("level",0)!=index:select("")
	queue_redraw()

static func wipes(snapshot:Dictionary) -> Dictionary:
	var jobs:={}
	for task in snapshot.get("tasks",[]):
		var surface:String=task.get("context",{}).get("surface","")
		if surface.begins_with("table:") or surface.begins_with("chairs:"):
			jobs[surface.get_slice(":",1)]=true
	return jobs

func setup(room,snapshot:Dictionary,interactive:=false) -> void:
	name="HostFloor"
	mouse_filter=MOUSE_FILTER_STOP if interactive else MOUSE_FILTER_PASS
	mouse_exited.connect(_hover.bind(""))
	if interactive:
		# Keep the floor's draw list intact while pointing between tables.
		highlight=Control.new()
		highlight.mouse_filter=MOUSE_FILTER_IGNORE
		add_child(highlight)
		highlight.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		highlight.draw.connect(_draw_selection)
	resized.connect(queue_redraw)
	var stand:Dictionary=snapshot.hostStand
	var cleaning:=wipes(snapshot)
	for t in stand.floorTables:
		if not t is Dictionary or not t.get("tableObjectId"):continue
		var party=t.get("partyId")
		# A hold for training, cleaning or incoming guests is independent
		# of both physical occupancy and the host's seating preference.
		var blocked:bool=t.get("blocked",false)
		var state:=State.EMPTY
		if t.get("sat",false):state=State.SAT
		elif cleaning.has(t.tableObjectId.trim_suffix("/2")):state=State.WIPE
		elif blocked:state=State.BLOCKED
		elif t.get("held",false):state=State.HELD
		tables[t.tableObjectId]={"label":t.label,"seats":int(t.seats),"status":state,"party":party,
			"blocked":blocked,"serverId":t.get("serverId"),
			"sectionIndex":int(t.get("sectionIndex",-1)),"serverName":t.get("serverName")}
		if not blocked and state in [State.EMPTY,State.WIPE] and not t.get("held",false):available+=1
		if party:
			if not groups.has(party):groups[party]=[]
			groups[party].append(t.tableObjectId)
	update_layout(room,snapshot.layout)

func select(id:String) -> void:
	selected=id if tables.has(id) else ""
	if selected and tables[selected].get("level",0)!=level:show_level(tables[selected].level)
	table_selected.emit(_selection())
	if highlight:highlight.queue_redraw()

func _selection() -> Array:
	if not selected:return []
	# A joined check spans a party, but a seating preference belongs to a
	# single physical table, even if it is temporarily pushed next to another.
	return [selected] if single_selection else groups.get(tables[selected].party,[selected])

func _hover(id:String) -> void:
	if id==hovered:return
	hovered=id
	mouse_default_cursor_shape=CURSOR_POINTING_HAND if id and highlight else CURSOR_ARROW
	if highlight:highlight.queue_redraw()

func _get_tooltip(point:Vector2) -> String:
	var id:=_table_at(point)
	if not id:return ""
	var item:Dictionary=tables[id]
	var info:="%s   ·   %d seats   ·   %s"%[item.label,item.seats,item.serverName if item.serverName else "Unassigned"]
	return info if sections_mode else info+"   ·   "+status_text(item)

func _table_at(point:Vector2) -> String:
	for id in _hitboxes:
		if _hitboxes[id].has_point(point):return id
	if not sections_mode:
		# On compact tables, the status dot sits just above the chairs.
		for id in _hitboxes:
			if _hitboxes[id].grow_individual(3.,8.,3.,0.).has_point(point):return id
	return ""

static func status_text(item:Dictionary) -> String:
	if item.status==State.SAT and item.blocked:return "Sat · Blocked"
	if item.status==State.WIPE and item.blocked:return "Wipe · Blocked"
	return STATES[item.status]

func _draw_selection() -> void:
	if selected:
		for id in _selection():
			if not _hitboxes.has(id):continue
			highlight.draw_style_box(UI.box(Color.TRANSPARENT,Color("54f4fb"),9,3),_hitboxes[id].grow(3.))
	if hovered and hovered!=selected and _hitboxes.has(hovered):
		highlight.draw_style_box(UI.box(Color.TRANSPARENT,PAPER,9,2),_hitboxes[hovered].grow(2.))
	if not sections_mode:_occupancy(highlight)

func _gui_input(event:InputEvent) -> void:
	if not (event is InputEventMouseMotion or event is InputEventMouseButton):return
	var id:=_table_at(event.position)
	_hover(id)
	if highlight and id and event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
		select(id)
		accept_event()

func update_layout(room,next:Dictionary) -> void:
	if layout and layout.objects==next.objects and layout.get("tableSlides")==next.get("tableSlides") and layout.walls==next.walls and layout.get("cells")==next.get("cells") and layout.get("site")==next.get("site"):return
	layout=next
	fixtures.clear()
	var count:=1+int(layout.get("site",{}).get("upper",[]).size())
	if floors:floors.queue_free()
	floors=floor_tabs(self,count,show_level)
	level=mini(level,count-1)
	mark_floor(floors,level)
	var slides:Dictionary={}
	for s in layout.get("tableSlides",[]):slides[s.id]=s
	for o in layout.objects:
		var def:Dictionary=room.furniture_definition(o.definitionId) if room else {}
		var dims:=Vector2(o.get("width",def.get("width",1)),o.get("height",def.get("height",1)))
		var rotated:=int(o.rotation)%180!=0
		if rotated:dims=Vector2(dims.y,dims.x)
		var actual:Dictionary=slides.get(o.id,o)
		var grid:=Rect2(Vector2(actual.x,actual.y),dims)
		if o.definitionId=="bar-pair" and tables.has(o.id+"/2"):
			var size_tile:=dims*(Vector2(1,.5) if rotated else Vector2(.5,1))
			for i in 2:
				var stool:Dictionary=tables[o.id+("/2" if i else "")]
				var offset:=Vector2.RIGHT.rotated(deg_to_rad(o.rotation))*(.75 if i else -.75)
				stool.grid=Rect2(grid.get_center()+offset-size_tile*.5,size_tile)
				stool.level=int(o.get("level",0))
				stool.rotated=rotated
				stool.round_top=false
				stool.chairs=[]
				stool.counter=deg_to_rad(o.rotation)
			continue
		if tables.has(o.id):
			var item:Dictionary=tables[o.id]
			item.grid=grid
			item.level=int(o.get("level",0))
			item.rotated=rotated
			item.round_top=o.definitionId.begins_with("table-round-")
			item.chairs=[]
			item.counter=deg_to_rad(o.rotation) if o.definitionId in ["bar-seat","bar-pair"] else null
			if item.round_top or o.definitionId.begins_with("table-square-"):
				# The map looks down the same -Z axis as the restaurant plan.
				# Move the chair backs to the rim to leave room for the number.
				var turn:=deg_to_rad(o.rotation)
				for seat in DiningTables.seat_positions(item.round_top,item.seats):
					var angle:float=turn-seat.yaw
					var normal:=Vector2.UP.rotated(angle)
					var hip:=Vector2(seat.x,-seat.y).rotated(turn)
					var center:=hip+normal*(dims.x*.435-hip.dot(normal))
					item.chairs.append(Transform2D(angle,center))
		else:
			fixtures.append({"sku":o.definitionId,"grid":grid,"level":int(o.get("level",0))})
	queue_redraw()

func _px(grid:Rect2) -> Rect2:
	return Rect2(origin+grid.position*scale_px,grid.size*scale_px)

func _caption(bounds:Rect2,caption:String,color:Color,pt:int,font:Font) -> void:
	var wide:=font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
	pt=mini(pt,floori(pt*(bounds.size.x-3)/maxf(1.,wide)))
	if pt<8:return
	var y:=bounds.get_center().y+(font.get_ascent(pt)-font.get_descent(pt))*.5
	draw_string(font,Vector2(bounds.position.x,roundf(y)),caption,HORIZONTAL_ALIGNMENT_CENTER,bounds.size.x,pt,color)

func _fixture(item:Dictionary) -> void:
	var r:=_px(item.grid).grow(-1.5)
	if r.size.x<3 or r.size.y<3:return
	var fill:=Color("315463")
	var center:=r.get_center()
	var text:=""
	match item.sku:
		"host-stand","host-stand-pro":
			fill=Color("117d83")
			text="Host"
		"service-station","server-station-pro":text="Drinks"
		"bar-well":
			fill=BAR
			text="Bar"
		"pass":text="Pass"
		"prep":text="Prep"
		"plants","large-planter":
			for i in 5:draw_circle(center+Vector2.RIGHT.rotated(i*TAU/5.)*scale_px*.21,scale_px*.23,Color("447c72"),true,-1.,true)
			draw_circle(center,scale_px*.19,Color("6ea88a"),true,-1.,true)
			return
	draw_style_box(UI.box(fill,Color("4d7380"),4),r)
	if item.sku=="range":
		for x in 3:
			for y in 2:
				var p:=r.position+r.size*Vector2((x+.5)/3.,(y+.5)/2.)
				draw_circle(p,minf(r.size.x/3.,r.size.y/2.)*.29,LINE,false,1.5,true)
	elif item.sku=="pos-terminal":
		var display:=Rect2(center-Vector2(.28,.24)*scale_px,Vector2(.56,.37)*scale_px)
		draw_rect(display,Color("a6c7cd"),false,1.4)
		draw_line(center+Vector2(-.2,.24)*scale_px,center+Vector2(.2,.24)*scale_px,LINE,2.)
	elif text and r.size.x>r.size.y*.8:
		_caption(r,text,PAPER if text=="Host" else Color("bed6db"),mini(15,floori(scale_px*.62)),body)

func _table(id:String) -> void:
	var item:Dictionary=tables[id]
	if not item.has("grid") or item.level!=level:return
	var r:=_px(item.grid)
	_hitboxes[id]=r
	var tint:=BAR if item.get("counter")!=null else SectionColors.section_color(item.sectionIndex)
	var seat_tint:=tint.darkened(.23)
	if item.get("counter")!=null:
		var toward:=Vector2.DOWN.rotated(item.counter)
		var center:=r.get_center()+toward*scale_px*.32
		var top:=Rect2(center-r.size*.5,r.size).grow_individual(1.,1.,1.,1.)
		top=top.grow_individual(-absf(toward.x)*scale_px*.36,-absf(toward.y)*scale_px*.36,
			-absf(toward.x)*scale_px*.36,-absf(toward.y)*scale_px*.36)
		draw_style_box(UI.box(tint,tint,3,1),top)
		for i in item.seats:
			var offset:float=0. if item.seats==1 else (i-.5)*1.5
			draw_circle(r.get_center()+Vector2(offset,-.665).rotated(item.counter)*scale_px,scale_px*.316,seat_tint,true,-1.,true)
		_caption(top,item.label,PAPER,clampi(floori(scale_px*.94),10,23),weight)
		return
	if item.chairs:
		var chair:=Vector2(scale_px*.73,r.size.x*.096)
		var back:=UI.box(seat_tint,Color.TRANSPARENT,3)
		for pose:Transform2D in item.chairs:
			draw_set_transform(r.get_center()+pose.origin*scale_px,pose.get_rotation())
			draw_style_box(back,Rect2(-chair*.5,chair))
		draw_set_transform(Vector2.ZERO)
		var top:=r.grow(-r.size.x*.16)
		if item.round_top:
			draw_circle(top.get_center(),top.size.x*.5,tint,true,-1.,true)
			draw_circle(top.get_center(),top.size.x*.5,tint,false,2.,true)
		else:
			draw_style_box(UI.box(tint,tint,3,2),top)
		_caption(top,item.label,INK,clampi(floori(scale_px*.96),10,23),weight)
		return
	var n:=ceili(item.seats*.5)
	var sideways:bool=item.rotated
	var along:=r.size.y if sideways else r.size.x
	var across:=r.size.x if sideways else r.size.y
	var thick:=clampf(across*.12,2.,7.)
	var seat_size:=Vector2(minf(scale_px*.72,along/n*.67),thick)
	if sideways:seat_size=Vector2(seat_size.y,seat_size.x)
	for i in item.seats:
		var spot:=Vector2((floorf(i*.5)+.5)*along/n,thick*.55 if i%2==0 else across-thick*.55)
		if sideways:spot=Vector2(spot.y,spot.x)
		draw_style_box(UI.box(seat_tint,Color.TRANSPARENT,3),Rect2(r.position+spot-seat_size*.5,seat_size))
	var pad:=Vector2(thick+2.,2.) if sideways else Vector2(2.,thick+2.)
	var top:=Rect2(r.position+pad,r.size-2.*pad)
	draw_style_box(UI.box(tint,tint,7,2),top)
	_caption(top,item.label,INK,clampi(floori(scale_px*.96),10,23),weight)

static func draw_marker(canvas:CanvasItem,at:Vector2,state:int,radius:float) -> void:
	canvas.draw_circle(at,radius+2.,Color("081d29"),true,-1.,true)
	match state:
		State.EMPTY:canvas.draw_circle(at,radius-1.,Color("b8d1d8"),false,1.7,true)
		State.SAT:canvas.draw_circle(at,radius,PAPER,true,-1.,true)
		State.HELD:
			# A pause symbol distinguishes a hold from a filled seat even without color.
			for side in [-1.,1.]:
				var x:Vector2=at+Vector2.RIGHT*side*radius*.35
				canvas.draw_line(x-Vector2.DOWN*radius*.70,x+Vector2.DOWN*radius*.70,Color("99dbff"),2.4,true)
		State.WIPE:
			canvas.draw_circle(at,radius,Color("ffca77"),true,-1.,true)
			canvas.draw_line(at-Vector2(radius*.6,0),at+Vector2(radius*.6,0),INK,2.,true)
		State.BLOCKED:
			for side in [-1.,1.]:
				var offset:=Vector2(side,1.)*radius*.76
				canvas.draw_line(at-offset,at+offset,Color("ffab93"),2.6,true)

func _occupancy(canvas:CanvasItem) -> void:
	var radius:=clampf(scale_px*.40,4.,7.)
	for id in _hitboxes:
		var bounds:Rect2=_hitboxes[id]
		var table:Dictionary=tables[id]
		# Keep small two-tops readable when the whole restaurant is in view.
		var span:=minf(bounds.size.x,bounds.size.y)
		var inset:=span*.11
		if table.chairs:inset=bounds.size.x*(.21 if table.round_top else .15)
		var y:=bounds.position.y+(-radius*.35 if span<36. else inset)
		draw_marker(canvas,Vector2(bounds.end.x-inset,y),table.status,radius)
		if table.status in [State.SAT,State.WIPE] and table.blocked:
			draw_marker(canvas,Vector2(bounds.position.x+inset,y),State.BLOCKED,radius)

func _draw() -> void:
	if not layout:return
	var dims:=Vector2(layout.width,layout.height)
	if dims.x<=0 or dims.y<=0:return
	var deck:Dictionary=layout if not level else layout.site.upper[level-1]
	var tabs:=Vector2(0,40) if floors else Vector2.ZERO
	var area:=Rect2(tabs,(size if sections_mode else size-Vector2(0,44))-tabs)
	draw_style_box(UI.box(Color("0b202d"),Color("325767"),15),area)
	scale_px=minf((area.size.x-32.)/dims.x,(area.size.y-32.)/dims.y)
	origin=area.get_center()-dims*scale_px*.5
	for cell in deck.get("cells",[]):
		var r:=Rect2(origin+Vector2(cell.x,cell.y)*scale_px,Vector2.ONE*scale_px)
		var tile:=Color("224050") if cell.roomTag=="dining" else Color("182f3f")
		if not cell.walkable:tile=Color("2b4756")
		draw_rect(r.grow(.3),tile)
	for f in fixtures:
		if f.level==level:_fixture(f)
	for s in layout.get("site",{}).get("stairs",[]):
		if int(s.level) not in [level-1,level]:continue
		var flight:=_px(Rect2(s.x,s.y,3,8))
		draw_rect(flight,Color("365867"))
		for step in range(1,8):
			var left:Vector2=flight.position+Vector2.DOWN*scale_px*step
			draw_line(left,left+Vector2.RIGHT*flight.size.x,LINE,1.)
		_caption(flight,"Up" if s.level==level else "Down",PAPER,15,weight)
	for wall in deck.walls:
		var ends:Array=WALLS.get(wall.edge,[])
		if not ends or wall.openingType in ["door","service-door","arch"]:continue
		var base:=origin+Vector2(wall.x,wall.y)*scale_px
		var window:bool=wall.openingType=="window"
		draw_line(base+ends[0]*scale_px,base+ends[1]*scale_px,Color("91ced2") if window else LINE,1.6 if window else 3.,true)
	for ids in groups.values():
		for i in range(1,ids.size()):
			var a:Dictionary=tables[ids[i-1]]
			var b:Dictionary=tables[ids[i]]
			if a.has("grid") and b.has("grid") and a.level==level and b.level==level:
				draw_dashed_line(_px(a.grid).get_center(),_px(b.grid).get_center(),PAPER,2.,5.)
	_hitboxes.clear()
	for id in tables:_table(id)
	if highlight:highlight.queue_redraw()
	if sections_mode:return
	if not highlight:_occupancy(self)
	var gap:=size.x/STATES.size()
	for i in STATES.size():
		var y:=size.y-16.
		draw_marker(self,Vector2((i+.5)*gap-34.,y),i,6.)
		_caption(Rect2((i+.5)*gap-25.,y-16.,77.,32.),STATES[i],PAPER,17,body)
