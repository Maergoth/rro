extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
const History=preload("res://scripts/construction_history.gd")
## Pointer-driven construction. The server validates dimensions, swaps and spending.
const Room=preload("res://scripts/iso_room.gd")
const Brush=preload("res://scripts/construction_brush.gd")
const Site=preload("res://scripts/commercial_site_draft.gd")
const STAMPS:=["stairs","remove-stairs","bay"]
var bay_turn:=0
var moving_bay:=-1
var stamp_pressed:=false
var draft:=preload("res://scripts/restaurant_draft.gd").new()
var room_fill:=false
var room_selection:Dictionary={}
signal plan_changed
signal reload_requested
const INK=Color("102c2b")
const PALE=Color("f4eee0")
const MINT=Color("70e3bd")
const GOLD=Color("ffc267")
const RED=Color("ff8670")
signal tool_changed(tool: String,id: String)
signal view_changed(first_person:bool)
signal holding_piece(active:bool)
const LABELS={"clear":"Clear land","build":"First room","space":"Parking","tabletop":"Tabletop","outdoor":"Patio","indoor":"Furniture","east":"East wing","south":"South wing"}
signal edit(action: String,payload: Dictionary)
var iso:=Room.new()
var ground_city
var surroundings:=preload("res://scripts/build_surroundings.gd").new()
var walk:=preload("res://scripts/restaurant_build_view.gd").new()
var blocked:Callable
var fit:=preload("res://scripts/builder_fit.gd").new()
var protected_cells:Dictionary=fit.reserved
var partitions:Dictionary=fit.partitions
var ghost_parts:Array[MeshInstance3D]=[]
var valid_tint:=preview_tint(Color("37ff82"))
var warning_tint:=preview_tint(GOLD)
var invalid_tint:=preview_tint(Color("ff4131"))
var plan: Dictionary={}
var venue_name:=""
var catalog: Dictionary={}
var tray: Array=[]
var thumbs: Dictionary={}
var pins: Array=[]
var buttons: Array=[]
var choices: Array=[]
var hits: Array=[]
var target: Dictionary={}
var centre:=Vector2.ZERO
var pointer:=Vector2(-100,-100)
var held: Dictionary={}
var origin:=Vector2.ZERO
var drag: Dictionary={}
var ghost: Node3D
var preview: Dictionary={}
var ok:=false
var pending:=false
var elapsed:=0.
var status:=""
var expiry:=0.
var snap_visible:=true
var hover: Dictionary={}
var dragging_mouse:=false
var catalog_drag:=false
var brush:=""
var brush_id:=""
var stroke: Dictionary={}
var caption:=""
var reason:=""
var price:=0
var bounds:=Rect2i()
var tiles: Dictionary={}
var edges: Dictionary={}
var dividers: Array=[]
var materials: Dictionary={}

# A Shift-click keeps the same room and quote while the pointer moves.
# Store horizontal strips so the overlay draws one quad per run of tiles.
func prepare_room(extent:Vector2i) -> Dictionary:
	var start:=Vector2i(floor_grid(origin).floor())
	var paint:=brush_id if brush=="wall" else ""
	var selection:=Brush.room(start,plan.walls,Rect2i(Vector2i.ZERO,extent),not plan.has("site"),paint)
	if selection.issue:return selection
	var members:Dictionary=selection.members
	var strips:Array[Rect2i]=[]
	var points:Array=[]
	for index:int in members:
		var x:=index%extent.x
		var y:=floori(float(index)/extent.x)
		if brush=="floor":points.append({"x":x,"y":y})
		if x>0 and members.has(index-1):continue
		var length:=1
		while x+length<extent.x and members.has(index+length):length+=1
		strips.append(Rect2i(x,y,length,1))
	selection.strips=strips
	if brush=="floor":
		selection.stroke={"surfaceId":brush_id,"cells":points}
		selection.caption="%d tiles"%points.size()
	else:
		selection.stroke={"walls":selection.boundary.values()}
		selection.caption="%d wall segments"%selection.boundary.size()
	selection.quote=draft.quote(brush,selection.stroke)
	return selection

func _ready() -> void:
	clip_contents=true
	mouse_filter=Control.MOUSE_FILTER_STOP
	add_child(iso)
	iso.show_behind_parent=true
	iso.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	iso.load_supplies()
	for item in iso.supply_goods.values():
		if item.has("ground"):tray.append(item)
		if not item.has("ground") and not item.has("socket"):continue
		var path: String=Room.MODEL_ROOT+"thumb-"+item.code+".bin"
		if FileAccess.file_exists(path):
			var img:=Image.new()
			if img.load_webp_from_buffer(FileAccess.get_file_as_bytes(path))==OK:
				img.generate_mipmaps()
				thumbs[item.code]=ImageTexture.create_from_image(img)
	visibility_changed.connect(suspend)

static func preview_tint(color:Color) -> StandardMaterial3D:
	var mat:=StandardMaterial3D.new()
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color(color,.59)
	return mat

func suspend() -> void:
	walk.capture(false)
	cancel()

func _exit_tree() -> void:
	surroundings.release()
	walk.capture(false)

func toggle_view() -> void:
	if pending or not plan:return
	cancel()
	expiry=0.
	hover={}
	iso.is_panning=false
	walk.perspective(self,not iso.eye_view)
	view_changed.emit(iso.eye_view)

func jump_to(patio:bool) -> void:
	if not walk.jump(plan,patio):
		say("No open space in that area.")
		return
	walk.capture(true)
	if drag:refresh_drag(size*.5)

func apply_layout(data: Dictionary,furniture: Array,construction: Dictionary={}) -> void:
	pending=false
	for item in construction.get("surfaces",[])+construction.get("wallStyles",[]):materials[item.id]=item
	if catalog.is_empty():
		for item in furniture:catalog[item.id]=item
	var previous:int=draft.level if plan.get("restaurantId","") and plan.restaurantId==data.get("restaurantId") else 0
	draft.setup(data,catalog,materials,iso.supply_goods)
	if previous:draft.go_level(previous)
	rebuild_projection()

func go_level(level:int) -> void:
	if pending or not draft.go_level(level):return
	# Keep the original ID and price while carrying a piece up the stairs
	# or using the floor buttons. Cancel still leaves it on its old floor.
	var carrying:=drag if drag.get("slot")=="indoor" else {}
	var by_mouse:=dragging_mouse
	rebuild_projection()
	if carrying:
		begin_drag(carrying,by_mouse)
		drag.rotation=carrying.rotation
		refresh_drag(pointer)
	say("Floor %d"%(level+1))

func rebuild_projection() -> void:
	cancel()
	plan=draft.plan
	tiles={}
	edges={}
	if not is_same(fit.plan,plan):fit.prepare(plan)
	for c in plan.cells:
		var tile:=Vector2i(c.x,c.y)
		tiles[tile]=c.surfaceId
	dividers=[]
	for w in plan.walls:
		var side:int=walk.EDGES.find(w.edge)
		edges[Vector3i(w.x,w.y,side*90)]=w
		var axis:=Vector2.RIGHT if w.edge in ["north","south"] else Vector2.DOWN
		var start:=Vector2(w.x,w.y)+Vector2(int(w.edge=="east"),int(w.edge=="south"))
		if (axis==Vector2.RIGHT and start.y>0 and start.y<plan.height) or (axis==Vector2.DOWN and start.x>0 and start.x<plan.width):
			dividers.append([start,start+axis,w.openingType in ["door","service-door","arch"]])
	if ground_city and not surroundings.scene:
		surroundings.restaurant(ground_city,iso,venue_name,Vector2(plan.width,plan.height)*.5)
	iso.update_snapshot({"layout":plan,"restaurant":{"name":venue_name,"frontage":plan.frontage}})
	if ground_city:surroundings.set_level(draft.level)
	if iso.eye_view:walk.rebuild(self)
	frame()
	queue_redraw()
	plan_changed.emit()

func history(forward:bool) -> void:
	if pending or not (draft.can_redo() if forward else draft.can_undo()):return
	if forward:draft.redo()
	else:draft.undo()
	rebuild_projection()
	say("Redone" if forward else "Undone")

func save_plan() -> void:
	if pending or not draft.dirty():return
	var issue:=draft.save_issue()
	if issue:
		say(issue)
		return
	walk.capture(false)
	apply_edit("draft",draft.payload())

func discard_plan() -> void:
	if pending:return
	draft.discard()
	rebuild_projection()
	say("Draft discarded")
	reload_requested.emit()

func frame() -> void:
	if iso.eye_view:return
	iso.refresh_camera()
	if size.y<1:return
	iso.lens.size*=size.y/maxf(size.y-68.,250.)
	iso.lens.position+=iso.on_floor(size*.5-Vector2(0,16))-iso.on_floor(size*.5)

func _notification(what: int) -> void:
	if what==NOTIFICATION_RESIZED and is_node_ready():frame.call_deferred()
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT] and is_node_ready():suspend()

func _process(dt: float) -> void:
	if not is_visible_in_tree():return
	elapsed+=dt
	if iso.eye_view and walk.looking:
		if not is_processing_input() or (blocked.is_valid() and blocked.call()):
			walk.capture(false)
		elif not pending and walk.advance(dt) and drag:refresh_drag(size*.5)
	queue_redraw()

func cancel() -> void:
	walk.restore()
	ghost_parts.clear()
	if is_instance_valid(ghost):ghost.free()
	ghost=null
	choices=[]
	target={}
	if drag:holding_piece.emit(false)
	drag={}
	held={}
	preview={}
	dragging_mouse=false
	catalog_drag=false
	brush=""
	moving_bay=-1
	stamp_pressed=false
	bay_turn=0
	room_fill=false
	room_selection={}
	stroke={}
	ok=false
	tool_changed.emit("select","")

func say(message: String) -> void:
	status=message
	expiry=elapsed+3.5

func apply_edit(action: String,data: Dictionary) -> void:
	if pending:return
	var retained:=brush
	var style:=brush_id
	cancel()
	var site_edit:bool=plan.has("site") and (action in ["stairs","level","parking"] or (action=="lot" and data.action in ["move","place","remove","swap","clear"]))
	if plan.has("draftVersion") and (site_edit or action in ["floor","wall","place","move","sell"]):
		var issue:=draft.stage(action,data)
		if issue:
			say(issue)
			return
		rebuild_projection()
		if retained in ["floor","wall","erase","strip"]:
			brush=retained
			brush_id=style
			tool_changed.emit(brush,brush_id)
		return
	if action!="draft" and draft.dirty():
		say("Save or discard the plan first.")
		return
	pending=true
	plan_changed.emit()
	edit.emit(action,data)

func pick_tool(tool: String, id: String, offer:Dictionary={}) -> void:
	if pending:return
	cancel()
	expiry=0
	if tool=="select":return
	if tool in ["add-storey","remove-storey"]:
		if iso.eye_view:toggle_view()
		apply_edit("level",{"remove":tool=="remove-storey"})
		return
	if tool=="object":
		begin_drag({"slot":"indoor","sku":id,"ref":"","entry":offer},false)
		if not iso.eye_view:ghost.hide()
	elif tool=="prop":
		for item in tray:
			if item.id==id:
				place_ring({"slot":"outdoor","sku":"","ref":"","point":size*.5},item)
				break
	else:
		if iso.eye_view:toggle_view()
		brush=tool
		brush_id=id
	tool_changed.emit(tool,id)

func start_drag(tool: String,id: String,pos: Vector2,offer:Dictionary={}) -> void:
	if pending:return
	if tool=="object":
		pick_tool(tool,id,offer)
	else:
		for item in tray:
			if item.id==id:
				begin_drag({"slot":"outdoor","sku":item.variants[0].key,"ref":""},false)
				tool_changed.emit(tool,id)
				ghost.hide()
				break
	catalog_drag=true
	pointer=get_global_transform_with_canvas().affine_inverse()*pos
	refresh_drag(pointer)

func floor_grid(pos: Vector2) -> Vector2:
	var p:=ground(pos)
	return Vector2(p.x,p.z)*2.

func grid_pixel(v: Vector2) -> Vector2:
	return at(Vector3(v.x,0,v.y)*.5)

func edge_points(axis: String) -> PackedVector2Array:
	var e:=axis=="east"
	return PackedVector2Array([grid_pixel(Vector2(plan.width,0) if e else Vector2(0,plan.height)),grid_pixel(Vector2(plan.width,plan.height))])

func start_expansion(axis: String) -> void:
	held={}
	brush=axis
	expiry=0
	update_stroke(pointer)

func issue(w: int,h: int) -> String:
	if w>mini(64,int(plan.lot.width)) or h>mini(64,int(plan.lot.height)):return "Past the property line"
	for ob in plan.lot.obstacles:
		if ob.x-ob.span*.5<w*.5+.4 and ob.z-ob.span*.5<h*.5+.95:return "Clear the "+str(ob.kind).to_lower()+" first"
	for b in plan.parking:
		if b.space and w>b.index*8 and h*.5>iso.street:return "Remove parking bay %d first"%(b.index+1)
	for obj in plan.outside:
		var r:=outdoor_rect(obj)
		if r.position.x<w*.5+.4 and r.position.y<h*.5+.95:return "Move outdoor furniture first"
	return ""

func stroke_action() -> String:
	match brush:
		"east","south":return "expand"
		"floor","strip":return "floor"
		"bay":return "parking"
		"stairs","remove-stairs":return "stairs"
		_:return "wall"

func update_stroke(pos: Vector2) -> void:
	var g:=floor_grid(pos)
	var extent:=Vector2i(plan.width,plan.height)
	var end:=Vector2i(g.floor())
	ok=false
	stroke={}
	reason=""
	price=0
	if brush in ["east","south"]:
		var east:=brush=="east"
		var delta:=g-floor_grid(origin)
		var n:=clampi(roundi(delta.x if east else delta.y),0,12)
		var add:=Vector2i(n,0) if east else Vector2i(0,n)
		stroke={"addWidth":add.x,"addHeight":add.y,"fromWidth":plan.width,"fromHeight":plan.height}
		bounds=Rect2i(Vector2i(extent.x,0) if east else Vector2i(0,extent.y),Vector2i(n,extent.y) if east else Vector2i(extent.x,n))
		price=bounds.get_area()*int(plan.lot.buildRate)
		reason=issue(extent.x+add.x,extent.y+add.y)
		if n==0:reason="Drag outward along the arrow"
		caption="+%.1f m   ·   +%.2f m²   ·   %s   ·   Door included"%[n*.5,bounds.get_area()*.25,cash(price)]
	elif brush in STAMPS:
		var span:Vector2i=Site.FLIGHT
		if brush=="bay":span=Vector2i(17,8) if bay_turn%180 else Vector2i(8,17)
		if brush=="remove-stairs":span=Vector2i.ONE
		var corner:=Vector2i((g-Vector2(span)*.5).round())
		if brush=="remove-stairs":corner=end
		bounds=Rect2i(corner,span)
		stroke={"x":corner.x,"y":corner.y,"remove":brush=="remove-stairs"}
		if brush=="bay":
			stroke.merge({"bay":moving_bay,"sku":brush_id,"rotation":bay_turn})
			caption="Bay   ·   %d°"%bay_turn
		elif brush=="remove-stairs":
			for s in plan.site.stairs:
				if draft.level in [int(s.level),int(s.level)+1] and Site.flight(s).has_point(end):
					bounds=Site.flight(s)
					break
			caption="Remove stairs"
		else:caption="Floor %d to %d"%[draft.level+1,draft.level+2]
	elif room_fill:
		if not room_selection:room_selection=prepare_room(extent)
		if room_selection.issue:
			reason=room_selection.issue
			say(reason)
			return
		stroke=room_selection.stroke
		caption=room_selection.caption
		if not Brush.contains(room_selection.members,end,extent):reason="Release in the selected room."
	elif brush in ["floor","strip"]:
		bounds=Brush.area(floor_grid(origin),g,extent)
		stroke={"surfaceId":brush_id,"area":{"x":bounds.position.x,"y":bounds.position.y,"width":bounds.size.x,"height":bounds.size.y}}
		if brush=="strip":stroke["erase"]=true
		caption="%.2f m²"%(bounds.get_area()*.25)
	else:
		var first:=floor_grid(origin).clamp(Vector2.ZERO,Vector2(extent))
		var opening:="solid" if brush=="wall" else brush
		var tip:=g
		if brush=="wall" and first.distance_to(g)>.22:
			var corner:=Brush.vertex(first,extent)
			tip=Brush.vertex(g,extent)
			if absf(first.x-g.x)>=absf(first.y-g.y):tip.y=corner.y
			else:tip.x=corner.x
			if tip!=corner:first=corner
		if opening in ["door","arch","service-door"]:first=Brush.opening_anchor(plan.walls,first)
		var run:=Brush.wall(first,tip,opening,extent)
		var n:int=run.high-run.low+1
		bounds=Rect2i(Vector2i(run.a),Vector2i(run.b-run.a))
		stroke={"x":run.low if run.across else run.tile,"y":run.tile if run.across else run.low,
			"length":n,"edge":run.edge,"openingType":opening,"wallStyleId":brush_id,"rotation":Brush.EDGES.find(run.edge)*90}
		caption="%.1f m"%(n*.5)
	if brush not in ["east","south"] and not reason:
		var quote:Dictionary=room_selection.quote if room_fill else draft.quote(stroke_action(),stroke)
		reason=quote.issue
		price=quote.cost
		caption+="   ·   "+("+" if price<0 else "")+cash(absi(price))
	if price>plan.treasuryCents:reason="Need "+cash(price-plan.treasuryCents)+" more"
	if not Rect2(Vector2.ZERO,size).has_point(pos):reason="Outside the editor"
	ok=reason.is_empty()

func finish_stroke() -> void:
	if not ok:
		say(reason+"   ·   No charge")
		cancel()
		return
	apply_edit(stroke_action(),stroke)

func draw_work() -> void:
	if plan.width==0:return
	# The near walls are cut away by the camera. Keep their partitions legible at floor level.
	for segment in dividers:
		var start:=grid_pixel(segment[0])
		var end:=grid_pixel(segment[1])
		draw_line(start,end,INK,5.,true)
		draw_line(start,end,MINT if segment[2] else Color("e1bd91"),3.,true)
	if not drag and not choices:
		for c in plan.connections:
			var a:=grid_pixel(Vector2(c.x+.5,c.y+.5))
			var b:=grid_pixel(Vector2(c.nx+.5,c.ny+.5))
			draw_line(a,b,MINT,3,true)
			draw_circle(a,3,MINT)
			draw_circle(b,3,MINT)
	if not brush and not drag and not choices:
		for key in ["east","south"]:
			var line:=edge_points(key)
			var hot: bool=hover.get("slot")==key
			var locked: bool=plan.width>=plan.lot.width if key=="east" else plan.height>=plan.lot.height
			if not locked:draw_line(line[0],line[1],GOLD if hot else Color(MINT,.75),5 if hot else 3,true)
		return
	if not brush:return
	if not brush in ["east","south"]:
		var pale:=Color(.9,1.,1.,.27)
		for x in int(plan.width)+1:draw_line(grid_pixel(Vector2(x,0)),grid_pixel(Vector2(x,plan.height)),pale,1,true)
		for y in int(plan.height)+1:draw_line(grid_pixel(Vector2(0,y)),grid_pixel(Vector2(plan.width,y)),pale,1,true)
	if not stroke:return
	var tone:=MINT if ok else RED
	var a:=Vector2(bounds.position)
	var b:=Vector2(bounds.end)
	if room_fill:
		for strip:Rect2i in room_selection.strips:
			var middle:=Vector3(strip.position.x+strip.size.x*.5,.04,strip.position.y+.5)*.5
			draw_colored_polygon(shape(middle,strip.size.x*.5,.50),Color(tone,.34))
	elif bounds.has_area():
		var c: Vector2=(a+b)*.25
		var path:=shape(Vector3(c.x,.02,c.y),bounds.size.x*.5,bounds.size.y*.5)
		if brush in STAMPS:
			draw_colored_polygon(path,Color(tone,.22))
			var arrow:=Vector2.UP.rotated(deg_to_rad(bay_turn))
			var from:=grid_pixel(c*2.-arrow*2.)
			var tip:=grid_pixel(c*2.+arrow*2.)
			var dir:=from.direction_to(tip)
			draw_line(from,tip,tone,3.,true)
			for side in [-1.,1.]:draw_line(tip,tip-dir.rotated(side*.56)*10.,tone,3.,true)
		outline(path,tone,3.)
	elif not brush in ["east","south"]:
		var start:=grid_pixel(a)
		var stop:=grid_pixel(b)
		var height:=at(Vector3(0,1.75,0))-at(Vector3.ZERO)
		outline(PackedVector2Array([start,stop,stop+height,start+height]),tone,2.)
		draw_line(start,stop,tone,5,true)
	var note: String=caption if ok else reason+"   ·   No charge"
	var w:=maxf(214,ThemeDB.fallback_font.get_string_size(note,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+40)
	var p:=Vector2(clampf(pointer.x,w*.5+6,size.x-w*.5-6),clampf(pointer.y-44,82,size.y-30))
	box(Rect2(p-Vector2(w*.5,19),Vector2(w,38)),INK,19,tone)
	text_at(p,note,16,tone,w-12)

func at(p: Vector3) -> Vector2:
	return iso.project_to_floor(p)

func ground(p: Vector2) -> Vector3:
	return iso.on_floor(p)

func box(rect: Rect2,color: Color,radius:=9,edge:=Color.TRANSPARENT) -> void:
	var bg:=StyleBoxFlat.new()
	bg.bg_color=color
	bg.set_corner_radius_all(radius)
	if edge.a>0:
		bg.border_color=edge
		bg.set_border_width_all(2)
	draw_style_box(bg,rect)

func text_at(p: Vector2,msg: String,pt:=14,tone:=PALE,width:=210.) -> void:
	draw_string(ThemeDB.fallback_font,p+Vector2(-width*.5,pt*.35),msg,HORIZONTAL_ALIGNMENT_CENTER,width,pt,tone)

func cash(cents: float) -> String:
	return ("$%.2f" if int(cents)%100 else "$%.0f")%(cents/100.)

func shape(c: Vector3,w: float,d: float) -> PackedVector2Array:
	var pts:=PackedVector2Array()
	for corner in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		pts.append(at(c+Vector3(corner.x*w*.5,0,corner.y*d*.5)))
	return pts

func outline(poly: PackedVector2Array,color: Color,weight:=2.) -> void:
	if poly.size()<3:return
	draw_colored_polygon(poly,Color(color,.14))
	poly.append(poly[0])
	draw_polyline(poly,color,weight,true)

func silhouette(node: Node3D,span: Vector3,color: Color) -> void:
	var points:=PackedVector2Array()
	for a in [-.5,.5]:
		for b in [0.,1.]:
			for c in [-.5,.5]:
				var local:=span*Vector3(a,b,c)
				if b==0.:local.y=float(node.get_meta("hanging_bottom",0.))-float(node.get_meta("base_height",0.))
				points.append(at(iso.room.to_local(node.to_global(local))))
	var hull:=Geometry2D.convex_hull(points)
	if hull.size()>3:
		hull.resize(hull.size()-1)
		outline(hull,color)

func pin(p: Vector3,slot: String,ref,sku: String,extra: Dictionary={}) -> void:
	var hit:={"point":at(p),"slot":slot,"ref":ref,"sku":sku}
	hit.merge(extra)
	pins.append(hit)

func item_for(sku: String) -> Dictionary:
	return iso.supply_goods[iso.supply_index[sku].code]

func rebuild_pins() -> void:
	pins=[]
	var z:float=iso.street
	for ob in plan.lot.obstacles:
		pin(Vector3(ob.x,1.36 if ob.kind=="Tree" else .42,ob.z),"clear",ob.id,"",{"ob":ob})
	for b in plan.parking:
		if b.blocked:continue
		if plan.has("site"):
			var middle:=Rect2(Site.bay_bounds(b)).get_center()*.5
			pin(Vector3(middle.x,.02,middle.y),"space",int(b.index),b.space,{"entry":b})
		else:pin(Vector3(b.x,.02,z+(7.93 if b.space else 4.6)),"space",int(b.index),b.space)
	for obj in plan.objects:
		if obj.has("tabletop") and iso.placed.has(obj.id):
			pin(iso.room.to_local(iso.placed[obj.id].global_position)+Vector3.UP*(obj.tabletop.height+.14),"tabletop",obj.id,obj.tabletop.sku)
	if plan.width==0:
		pin(Vector3(2.,0,2.),"build",0,"")
		return
	if plan.width<plan.lot.width:pin(Vector3(iso.map_size.x+.52,0,iso.map_size.y*.5),"east",0,"")
	if plan.height<plan.lot.height:pin(Vector3(iso.map_size.x*.5,0,iso.map_size.y+.52),"south",0,"")

func object_hit(pos: Vector2) -> Dictionary:
	var p:=ground(pos)
	var nearest: Dictionary={}
	var distance:=INF
	for entry in plan.outside:
		if not iso.outside.has(entry.id):continue
		var node: Node3D=iso.outside[entry.id]
		var dims: Array=iso.supply_index[entry.sku].size
		var tip:=at(node.position+Vector3.UP*dims[2])
		var base:=at(node.position)
		var side:=float(dims[0])*.5 if int(entry.rotation)%180==0 else float(dims[1])*.5
		var depth:=float(dims[1])*.5 if int(entry.rotation)%180==0 else float(dims[0])*.5
		var gap:=Geometry2D.get_closest_point_to_segment(pos,tip,base).distance_to(pos)
		var inside: bool=absf(p.x-entry.x)<side and absf(p.z-entry.z)<depth
		if (inside or gap<14) and gap<distance:
			distance=gap
			nearest={"slot":"outdoor","ref":entry.id,"sku":entry.sku,"point":pos,"entry":entry}
	if nearest:return nearest
	for obj in plan.objects:
		if not catalog.has(obj.definitionId) or not iso.placed.has(obj.id):continue
		var d:=floor_span(obj.definitionId,int(obj.rotation),obj)
		var centre3: Vector3=iso.placed[obj.id].position
		var gap:=at(centre3+Vector3.UP*.38).distance_to(pos)
		if (Rect2(Vector2(obj.x,obj.y),d).has_point(Vector2(p.x,p.z)*2.) or gap<16) and gap<distance:
			distance=gap
			nearest={"slot":"indoor","ref":obj.id,"sku":obj.definitionId,"point":pos,"entry":obj}
	return nearest

func hit_at(pos: Vector2) -> Dictionary:
	var closest:=21.
	var result: Dictionary={}
	if snap_visible:
		for a in pins:
			var delta: float=pos.distance_to(a.point)
			if delta<closest:
				result=a
				closest=delta
		if result:return result
	for p in pins:
		if p.slot in ["east","south"]:
			var line:=edge_points(p.slot)
			if Geometry2D.get_closest_point_to_segment(pos,line[0],line[1]).distance_to(pos)<7:return p
			var visible_wall:=sin(iso.angle)<0 if p.slot=="east" else cos(iso.angle)<0
			if visible_wall:
				var h:=at(Vector3(0,2.25,0))-at(Vector3.ZERO)
				if Geometry2D.is_point_in_polygon(pos,PackedVector2Array([line[0],line[1],line[1]+h,line[0]+h])):return p
	var hit:=object_hit(pos)
	if hit:return hit
	if snap_visible:
		var p:=ground(pos)
		for a in pins:
			if a.slot=="space" and plan.has("site"):
				if Rect2(Site.bay_bounds(a.entry)).has_point(Vector2(p.x,p.z)*2.):return a
				continue
			if a.slot=="space" and absf(p.x-plan.parking[a.ref].x)<1.96 and p.z>iso.street+1.1 and p.z<iso.street+8.45:
				return a
	return {}

func stroke_object(hit: Dictionary) -> void:
	var key: String=str(hit.ref)+"/"+hit.slot
	match hit.slot:
		"space":
			if plan.has("site"):
				var rect:=Rect2(Site.bay_bounds(hit.entry))
				var mid:=rect.get_center()*.5
				outline(shape(Vector3(mid.x,.03,mid.y),rect.size.x*.5,rect.size.y*.5),GOLD)
			else:outline(shape(Vector3(plan.parking[hit.ref].x,.03,iso.street+4.74),3.9,7.37),GOLD)
		"indoor":
			var node:Node3D=iso.placed[hit.ref]
			var entry:Dictionary=iso.library.index.get(node.get_meta("model_key",""),{})
			var footprint:=floor_span(hit.sku,0,hit.entry)*.5
			silhouette(node,Vector3(footprint.x/node.scale.x,entry.max[2] if entry else 1.,footprint.y/node.scale.z),MINT)
		_:
			if hit.sku=="" or not iso.supply_index.has(hit.sku):return
			var node: Node3D
			if hit.slot=="tabletop":node=iso.placed[hit.ref].get_node_or_null("Tabletop")
			elif hit.slot=="outdoor":node=iso.outside.get(hit.ref)
			else:node=iso.mounts.get(key)
			if not node:return
			var span: Array=iso.supply_index[hit.sku].size
			silhouette(node,Vector3(span[0],span[2],span[1]),GOLD)

func draw_pins() -> void:
	var pulse:=.5+.5*sin(elapsed*3.1)
	for a in pins:
		var p: Vector2=a.point
		var used: bool=a.sku!=""
		var hot: bool=hover==a
		var wing: bool=a.slot in ["east","south","build"]
		var color:=RED if a.slot=="clear" else GOLD if used else Color("cee5fd") if wing else MINT
		if a.slot in ["east","south"]:
			var axis: Vector2=(at(Vector3.RIGHT if a.slot=="east" else Vector3.BACK)-at(Vector3.ZERO)).normalized()
			var side:=axis.orthogonal()
			var tone:=GOLD if hover.get("slot")==a.slot else MINT
			draw_circle(p,17,INK,true,-1,true)
			draw_arc(p,16,0,TAU,32,tone,2,true)
			draw_line(p-axis*9,p+axis*9,tone,2.7,true)
			for k in [-1.,1.]:
				draw_line(p+axis*9,p+axis*2+side*6*k,tone,2.7,true)
			continue
		if not used:draw_arc(p,13+5*pulse,0,TAU,36,Color(color,.58-pulse*.45),1.8,true)
		draw_circle(p,14 if hot else 11,INK,true,-1,true)
		draw_arc(p,13 if hot else 10,0,TAU,36,color,1.8,true)
		if a.slot=="build":
			box(Rect2(p+Vector2(17,-15),Vector2(134,30)),INK)
			text_at(p+Vector2(84,0),"Build first room",13,GOLD)
		text_at(p,"×" if a.slot=="clear" else "+" if a.slot=="build" else "↻" if used else "+" if not wing else "E" if a.slot=="east" else "S",15 if used or wing else 19,color,30)
		if used and a.slot!="space":stroke_object(a)
	if hover:stroke_object(hover)

func thumbnail(item: Dictionary,index: int,rect: Rect2) -> void:
	if not thumbs.has(item.code):return
	var tex: Texture2D=thumbs[item.code]
	var w:=tex.get_width()/3.
	var h:=tex.get_height()/2.
	draw_texture_rect_region(tex,rect,Rect2(floori(index/2.)*w,(index%2)*h,w,h))

func button_at(rect: Rect2,label: String,action: String,active:=false,locked:=false) -> void:
	var hot:=rect.has_point(pointer)
	box(rect,GOLD if active else Color("264946") if hot and not locked else INK,8,Color("456865") if not active else GOLD)
	text_at(rect.get_center(),label,14,INK if active else Color("78918b") if locked else PALE,rect.size.x-4)
	buttons.append({"rect":rect,"action":action,"locked":locked})

func rotation_button(direction:int) -> Rect2:
	return Rect2(size.x-(158 if direction<0 else 110),12,43,36)

func draw_toolbar() -> void:
	buttons=[]
	var cx:=size.x*.5
	var count:=0
	for b in plan.parking:
		if b.space:count+=1
	box(Rect2(12,12,258,98 if plan.has("area") else 77 if plan.has("kitchen") else 56),INK,9,Color("527269"))
	text_at(Vector2(141,29),"%s   ·   %d m²"%[plan.lot.name,plan.lot.width*plan.lot.height/4],14,GOLD,246)
	var floor_area:float=plan.cells.size()*.25 if plan.has("site") else plan.width*plan.height*.25
	var info:="Floor %d"%(draft.level+1) if draft.level else "1 bay" if count==1 else "%d bays"%count
	text_at(Vector2(141,50),"%.2f m²    ·    %s    ·    %s / month"%[floor_area,info,cash(plan.lot.upkeepCents)],12,PALE,248)
	if plan.has("kitchen"):
		var kitchen: Dictionary=plan.kitchen
		var label: String="%d shared burners"%kitchen.capacity
		if kitchen.disabled:label+="    ·    %d offline"%kitchen.disabled
		elif not kitchen.capacity:label="Install a range or griddle to sear"
		text_at(Vector2(141,70),label,13,MINT if kitchen.capacity else GOLD,248)
	if plan.get("area"):
		text_at(Vector2(141,90),"%d sq ft   ·   Kitchen %d sq ft (%d%%)"%[plan.area.totalSqFt,plan.area.kitchenSqFt,plan.area.kitchenPercent],12,PALE,248)
	button_at(Rect2(size.x-276,12,113,36),"Anchors","pins",snap_visible)
	var turning:=not drag.is_empty() or brush=="bay"
	button_at(rotation_button(-1),"−90°" if turning else "↶","left",turning)
	button_at(rotation_button(1),"+90°" if turning else "↷","right",turning)
	button_at(Rect2(size.x-62,12,46,36),"Fit","reset")
	var hint: String="Drag a mint edge to expand   ·   Click a bay to mark it"
	if plan.has("site"):
		hint="Build above the floor below   ·   Lot tools for stairs" if draft.level else "Lay floors anywhere   ·   Lot tools for stairs and parking"
	if hover:
		var label: String=LABELS[hover.slot]
		if hover.slot=="clear":label=hover.ob.kind+"   ·   Clear for "+cash(hover.ob.costCents)
		elif hover.slot=="indoor":
			var item: Dictionary=catalog[hover.sku]
			label=item.name+("   ·   %d shared burners"%item.burners if item.get("burners") else "   ·   Drag or click")
			if hover.entry.get("softDrinkCapacity"):
				var machine:="button soda gun" if hover.sku=="bar-well" else "nozzle fountain"
				label="%s   ·   %d-%s"%[item.name,hover.entry.softDrinkCapacity,machine]
				if hover.entry.state=="broken" or hover.entry.wear>=100:label+="   ·   Needs repair"
			if item.get("dishPit"):
				var pit:Dictionary=hover.entry.get("dishPit",item.dishPit)
				var active: bool=plan.get("activeDishMachineId",hover.ref)==hover.ref
				var state: String="Active pit" if active else "Spare"
				if hover.entry.state=="broken":state="Needs repair"
				label="%s   ·   %d dirty   ·   %d clean"%[state,pit.dirtyCapacity,pit.cleanCapacity]
			if hover.entry.get("rank",1)>1:
				label="Rank %d   ·   "%hover.entry.rank+label
		elif hover.sku:label=item_for(hover.sku).name+"   ·   Click to change"
		elif hover.slot=="space":label="Bay %d   ·   Click to choose a parking type"%(hover.ref+1)
		elif hover.slot in ["east","south"]:label="Drag outward to expand    ·    A door is included"
		hint=label
	if drag:hint="Drop to place   ·   ±90° turns   ·   Esc cancels" if ok else (reason if reason else "Blocked")+"   ·   ±90° turns   ·   Esc cancels"
	if brush:
		if brush in ["east","south"]:hint="Drag outward and release to build    ·    Esc cancels"
		elif brush=="floor":hint="Drag tiles   ·   Shift-click to fill a room"
		elif brush=="wall":hint="Drag a wall   ·   Shift-click to paint a room"
		elif brush=="erase":hint="Drag over a wall to remove it"
		elif brush=="strip":hint="Drag to remove floor tiles"
		elif brush=="stairs":hint="Click to build stairs and a landing above"
		elif brush=="remove-stairs":hint="Click a flight to remove it"
		elif brush=="bay":hint="Click to mark a bay   ·   Q / E turns   ·   Esc cancels"
		else:hint="Click a wall edge to add the opening    ·    Esc cancels"
	if expiry>elapsed and not drag and not stroke:hint=status
	if pending:hint="Saving…"
	var width:=minf(size.x-559.,470.)
	if width>170:
		box(Rect2(cx-width*.5,13,width,34),Color("0c201ef5"),9)
		text_at(Vector2(cx,30),hint,13,MINT if not drag or ok else RED,width-12)
	button_at(Rect2(14,size.y-49,154,36),"Focus restaurant","focus",false,plan.width==0)
	box(Rect2(size.x-354,size.y-49,338,36),INK,12)
	text_at(Vector2(size.x-185,size.y-31),Bindings.hint("Wheel zoom   ·   Middle drag to pan   ·   Q / E rotate"),13,PALE,328)

func place_ring(hit: Dictionary,group: Dictionary={}) -> void:
	if iso.eye_view:walk.capture(false)
	target=hit
	centre=Vector2(clampf(hit.point.x,267,size.x-267),clampf(hit.point.y,197,size.y-197))
	choices=[]
	var slot: String=hit.slot
	if slot=="clear":
		choices=[{"title":"Clear "+hit.ob.kind,"sub":cash(hit.ob.costCents),"action":"clear","locked":hit.ob.costCents>plan.treasuryCents}]
	elif slot=="build":
		for dims in [[8,8],[10,12],[16,12],[20,16],[24,16],[28,20]]:
			var cost: int=dims[0]*dims[1]*plan.lot.buildRate
			choices.append({"title":"%d × %d m"%[dims[0]/2,dims[1]/2],"sub":cash(cost),"action":"build","value":dims,"locked":not room_ok(dims[0],dims[1]) or cost>plan.treasuryCents})
	elif slot=="space":
		var bay: Dictionary=hit.entry if plan.has("site") else plan.parking[hit.ref]
		if plan.has("site"):
			choices.append({"title":"Move bay","sub":"Q / E turns","action":"move-bay","locked":bool(bay.vehicle)})
		for item in iso.supply_goods.values():
			if item.get("socket","")!="bay":continue
			var v: Dictionary=item.variants[0]
			var installed: bool=hit.sku.begins_with(item.id+"-")
			var note: String=("In use" if bay.vehicle else "") if plan.has("site") else parking_issue(bay)
			choices.append({"title":"Accessible" if item.id=="accessible-parking-bay" else "Standard",
				"sub":"Current" if installed else note if note else cash(v.priceCents),
				"action":"fit","sku":v.key,"item":item,"index":0,"locked":installed or not note.is_empty() or v.priceCents>plan.treasuryCents})
		if hit.sku:
			choices.append({"title":"Remove bay","sub":"Vehicle parked" if bay.vehicle else "Includes fittings" if bay.side or bay.front else "No refund","action":"remove","locked":not str(bay.vehicle).is_empty()})
			if plan.has("site"):
				for mount in ["front","side"]:
					if plan.parkingOptions.any(func(opt):return opt.slot==mount):
						choices.append({"title":"Wheel stop" if mount=="front" else "Side fitting","sub":"Change" if bay[mount] else "Install","action":"mount","mount":mount,"locked":bool(bay.vehicle)})
	elif slot=="indoor":
		choices=[{"title":"Move","action":"move"},{"title":"Turn 90°","action":"turn"}]
		if hit.entry.has("tabletop"):choices.append({"title":"Tabletop","action":"tabletop"})
		var def: Dictionary=catalog[hit.sku].merged(hit.entry,true)
		var wear: float=clampf(hit.entry.wear,0.,100.)
		if wear or hit.entry.state!="operational":
			var base: int=maxi(1,roundi(def.get("repairCostCents",def.costCents*.22)))
			var repair: int=maxi(1,roundi(base*(1. if hit.entry.state=="broken" else maxf(.05,wear/100.))))
			choices.append({"title":"Repair   ·   %d%%"%wear,"sub":cash(repair),"action":"repair","locked":repair>plan.treasuryCents})
		var refund:=0 if hit.entry.get("rank")==10 or str(hit.ref).begins_with("pos_") else roundi(def.costCents*.4*(1.-wear/150.))
		if plan.has("draftVersion"):refund=draft.sale_value(str(hit.ref))
		choices.append({"title":"Cancel purchase" if str(hit.ref).begins_with("draft-") else "Sell" if refund else "Remove","sub":"+"+cash(refund) if refund else "No refund","action":"sell"})
	elif group:
		for j in 6:
			var v: Dictionary=group.variants[j]
			var installed: bool=hit.sku==v.key
			choices.append({"title":v.tier+" "+v.style,"sub":"Installed" if installed else cash(v.priceCents),
				"action":"fit","sku":v.key,"item":group,"index":j,"locked":installed or v.priceCents>plan.treasuryCents})
		if hit.sku and can_remove():choices.append({"title":"Remove","sub":"No refund","action":"remove"})
	elif slot=="outdoor":
		choices=[{"title":"Move","action":"move"},{"title":"Turn 90°","action":"turn"},{"title":"Change style","action":"style"},{"title":"Remove","sub":"No refund","action":"remove"}]
	else:
		var allowed: Array=[]
		for item in iso.supply_goods.values():
			if item.get("socket","")==slot:allowed.append(item)
		if allowed.size()==1:
			place_ring(hit,allowed[0])
			return
		for item in allowed:
			choices.append({"title":item.name.replace(" parking bay"," bay"),"sub":"From "+cash(item.variants[0].priceCents),"item":item,"index":0,"action":"family"})
		if hit.sku and can_remove():choices.append({"title":"Remove","sub":"No refund","action":"remove"})
	if choices.is_empty():cancel()

func can_remove() -> bool:
	return target.slot!="space" or not (target.entry.vehicle if plan.has("site") else plan.parking[target.ref].vehicle)

func parking_issue(bay: Dictionary) -> String:
	var footprint:=Rect2(bay.index*4.,iso.street,4.,8.6)
	for ob in plan.lot.obstacles:
		if footprint.intersects(Rect2(ob.x-ob.span*.5,ob.z-ob.span*.5,ob.span,ob.span)):return "Clear "+str(ob.kind).to_lower()+" first"
	for o in plan.outside:
		if footprint.intersects(outdoor_rect(o)):return "Move furniture"
	return ""

func draw_ring() -> void:
	hits=[]
	draw_rect(Rect2(Vector2.ZERO,size),Color("041c1a82"))
	var focus: Vector2=target.point
	if centre.distance_to(focus)>42:
		draw_line(focus,centre,GOLD,2,true)
		draw_circle(focus,6,GOLD)
	draw_circle(centre,131,Color("0a2321e0"),true,-1,true)
	draw_arc(centre,117,0,TAU,100,Color("619489"),2.,true)
	var label: String=LABELS.get(target.slot,"Parking")
	draw_circle(centre,64,INK,true,-1,true)
	draw_arc(centre,61,0,TAU,60,GOLD,1.5,true)
	text_at(centre-Vector2(0,13),label,14,GOLD,122)
	text_at(centre+Vector2(0,9),"×  Cancel",13,PALE,115)
	var n:=choices.size()
	var inspected: Dictionary={}
	for i in n:
		var opt: Dictionary=choices[i]
		var a: float=TAU*i/n-PI*.5
		var p:=centre+Vector2(cos(a)*191,sin(a)*148)
		var r:=Rect2(p-Vector2(72,40),Vector2(144,80))
		hits.append(r)
		var hot:=r.has_point(pointer)
		var locked: bool=opt.get("locked",false)
		var danger: bool=opt.action in ["remove","sell"]
		box(r,Color("dbcfc4") if locked else PALE,12,RED if danger else GOLD if hot else INK)
		if opt.has("item"):
			thumbnail(opt.item,opt.index,Rect2(p-Vector2(23,36),Vector2(46,38)))
		var y:=p.y+12 if opt.has("item") else p.y-6 if opt.has("sub") else p.y
		text_at(Vector2(p.x,y),opt.title,13,Color("8e3935") if danger else INK,139)
		if opt.has("sub"):text_at(Vector2(p.x,y+17),opt.sub,12,Color("94715d") if locked else Color("1b6656"),140)
		if hot:inspected=opt
	if inspected.has("sku"):
		var stats: Dictionary=inspected.item.variants[inspected.index].stats
		if stats.has("form"):
			var detail:="Form %d     Function %d     Upkeep %s / month"%[stats.form,stats.function,cash(stats.upkeepCents)]
			box(Rect2(size.x*.5-180,6,360,34),INK)
			text_at(Vector2(size.x*.5,23),detail,14,GOLD,350)

func action_choice(opt: Dictionary) -> void:
	if opt.get("locked",false):return
	var slot: String=target.slot
	var key: String=target.sku
	var ref: Variant=target.ref
	match opt.action:
		"move-bay":
			var turn:int=target.entry.rotation
			pick_tool("bay",key)
			bay_turn=turn
			moving_bay=int(ref)
			update_stroke(pointer)
		"mount":
			var next:=target.duplicate()
			next.slot=opt.mount
			next.sku=target.entry[opt.mount]
			place_ring(next)
		"clear":apply_edit("lot",{"action":"clear","id":ref})
		"build":apply_edit("expand",{"width":opt.value[0],"height":opt.value[1]})
		"style":place_ring(target,item_for(key))
		"family":place_ring(target,opt.item)
		"tabletop":
			for a in pins:
				if a.slot=="tabletop" and a.ref==ref:
					place_ring(a)
					break
		"move","turn":
			var src:=target
			begin_drag(src,false)
			if opt.action=="turn":
				drag.rotation=(int(drag.rotation)+90)%360
				refresh_drag(pointer,true)
				if ok:finish_drag()
				else:say("No turning space. Move or cancel.")
		"sell","repair":apply_edit(opt.action,{"id":ref})
		"fit","remove":
			var payload:={"sku":opt.get("sku",""),"replaceSku":key,"remove":opt.action=="remove"}
			if slot in ["space","front","side"]:
				payload.merge({"bay":ref,"slot":slot,"clearFittings":true})
				apply_edit("parking",payload)
			elif slot=="tabletop":
				payload.merge({"id":ref,"slot":slot})
				apply_edit("fitting",payload)
			elif ref=="":
				begin_drag({"slot":"outdoor","sku":opt.sku,"ref":""},false)
			else:
				payload.merge({"id":ref,"action":"remove" if opt.action=="remove" else "swap"})
				apply_edit("lot",payload)

func room_ok(w: int,h: int) -> bool:
	return issue(w,h).is_empty()

func outdoor_rect(o: Dictionary) -> Rect2:
	var d: Array=item_for(o.sku).ground
	var span:=Vector2(d[0],d[1]) if int(o.rotation)%180==0 else Vector2(d[1],d[0])
	return Rect2(Vector2(o.x,o.z)-span*.5,span)

func clear_ground(payload: Dictionary,r: Rect2) -> bool:
	if draft.site:
		reason=draft.yard_issue(Rect2(r.position*2.,r.size*2.),payload.id)
		return reason.is_empty()
	if not Rect2(0,0,iso.site_width,iso.site_depth).encloses(r):return false
	for ob in plan.lot.obstacles:
		if r.intersects(Rect2(ob.x-ob.span*.5,ob.z-ob.span*.5,ob.span,ob.span)):return false
	if plan.width and r.position.x<iso.map_size.x+.4 and r.position.y<iso.map_size.y+.95:return false
	for b in plan.parking:
		if b.space and r.intersects(Rect2(b.index*4.,iso.street,4.,8.6)):return false
	for obj in plan.outside:
		if obj.id!=payload.id and r.intersects(outdoor_rect(obj)):return false
	return true

func floor_span(id: String,turn: int,entry:Dictionary={}) -> Vector2:
	var def: Dictionary=catalog[id]
	var span:=Vector2(entry.get("width",def.width),entry.get("height",def.height))
	return Vector2(span.y,span.x) if turn%180 else span

func clear_floor(payload: Dictionary,r: Rect2) -> bool:
	if not Rect2(0,0,plan.width,plan.height).encloses(r):return false
	if plan.get("restroom"):
		var wc:Dictionary=plan.restroom
		if r.intersects(Rect2(wc.x,wc.y,wc.width,wc.height)):return false
		if plan.get("janitorDock") and r.intersects(Rect2(plan.janitorDock.x-1,plan.janitorDock.y-1,2,2)):return false
	for o in plan.objects:
		if o.id==payload.id:continue
		if r.intersects(Rect2(Vector2(o.x,o.y),floor_span(o.definitionId,int(o.rotation),o))):return false
	for c in plan.connections:
		if r.has_point(Vector2(c.x,c.y)) or r.has_point(Vector2(c.nx,c.ny)):return false
	for x in range(int(r.position.x),int(r.end.x)):
		for y in range(int(r.position.y),int(r.end.y)):
			var cell:=Vector2i(x,y)
			if protected_cells.has(cell) or (draft.site and not tiles.has(cell)):return false
			var mask:=int(partitions.get(cell,0))
			if (mask&1 and x+1<r.end.x) or (mask&2 and y+1<r.end.y):return false
	return true

const BAR_PARTS:=["bar-well","bar-seat","bar-pair"]

# Only walk the short runs of counters here. The server checks full routes
# from the door before charging for an edit.
func _bar_issue(candidate:Rect2) -> String:
	var ends:={}
	var rails:=[]
	var obstacles:=[]
	for o in plan.objects:
		if o.id==drag.ref:continue
		var r:=Rect2(Vector2(o.x,o.y),floor_span(o.definitionId,int(o.rotation),o))
		if o.definitionId in BAR_PARTS:rails.append([o.definitionId,int(o.rotation),r])
		obstacles.append(r)
	if drag.sku in BAR_PARTS:rails.append([drag.sku,int(drag.rotation),candidate])
	obstacles.append(candidate)
	var linked:={}
	var todo:=[]
	for i in rails.size():
		var part:Array=rails[i]
		var rect:=Rect2i(part[2])
		var along:=Vector2i.DOWN if int(part[1])%180 else Vector2i.RIGHT
		var across:=Vector2i(along.y,along.x)
		var width:=maxi(rect.size.x,rect.size.y)
		if part[0]=="bar-well":
			todo.append(i)
		else:
			var guest_side:=int(part[1]) in [0,270]
			var open:=[0,0]
			for side in 2:
				for j in width:
					var tile:=rect.position+j*along+across*(2 if side else -1)
					if not tiles.has(tile) or protected_cells.has(tile):continue
					if int(partitions.get(tile-across*side,0)) & (1 if along.y else 2):continue
					var free:=true
					for box_area:Rect2 in obstacles:
						if box_area.has_point(Vector2(tile)+Vector2(.5,.5)):
							free=false
							break
					if free:open[side]+=1
			if open[0 if guest_side else 1]<width:return "Keep the aisle behind the stools clear"
			if not open[1 if guest_side else 0]:return "Leave a serving spot behind the counter"
		for end in [rect.position,rect.position+along*width]:
			var key:=Vector3i(end.x,end.y,part[1])
			if not ends.has(key):
				ends[key]=i
				continue
			var mask:=1 if along.x else 2
			if (int(partitions.get(end-along,0))|int(partitions.get(end-along+across,0))) & mask:continue
			var other:int=ends[key]
			linked.get_or_add(other,[]).append(i)
			linked.get_or_add(i,[]).append(other)
	var reached:={}
	while todo:
		var next:int=todo.pop_back()
		if reached.has(next):continue
		reached[next]=true
		todo.append_array(linked.get(next,[]))
	return "" if reached.size()==rails.size() else "Join a bar end to end, facing the same way"

func begin_drag(hit: Dictionary,by_mouse: bool) -> void:
	cancel()
	drag=hit.duplicate(true)
	drag.rotation=int(drag.get("entry",{}).get("rotation",0))
	holding_piece.emit(true)
	drag.cost=0
	dragging_mouse=by_mouse
	if drag.slot=="outdoor":
		ghost=iso.mounted_art(iso.room,drag.sku,Vector3.ZERO)
		if drag.ref=="":drag.cost=item_for(drag.sku).variants[iso.supply_index[drag.sku].index].priceCents
	elif drag.ref=="" or not iso.placed.has(drag.ref):
		ghost=iso.place_furniture(iso.room,drag.sku,Vector3.ZERO,drag.get("entry",{}))
		if drag.ref=="":drag.cost=drag.get("entry",{}).get("costCents",catalog[drag.sku].costCents)
	else:
		ghost=iso.placed[drag.ref].duplicate()
		iso.room.add_child(ghost)
	if ghost is MeshInstance3D:ghost_parts.append(ghost)
	for part in ghost.find_children("*","MeshInstance3D",true,false):ghost_parts.append(part)
	if iso.eye_view:
		if (drag.slot=="indoor")!=walk.indoors():jump_to(drag.slot=="outdoor")
		walk.lift(drag)
		walk.capture(true)
	refresh_drag(pointer)

func refresh_drag(pos: Vector2,stay:=false) -> void:
	var g:=walk.aim() if iso.eye_view else ground(pos)
	var r: Rect2
	reason=""
	ghost.rotation.y=-deg_to_rad(drag.rotation)
	if drag.slot=="outdoor":
		var x: float=drag.entry.x if stay else snappedf(g.x,.25)
		var z: float=drag.entry.z if stay else snappedf(g.z,.25)
		preview={"action":"place" if drag.ref=="" else "move","id":drag.ref,"sku":drag.sku,"x":x,"z":z,"rotation":drag.rotation}
		r=outdoor_rect(preview)
		ghost.position=Vector3(x,-.029,z)
		ok=clear_ground(preview,r)
		if drag.ref=="" and plan.has("outdoorLimit") and plan.outside.size()>=plan.outdoorLimit:reason="Patio limit reached"
		drag.span=r.size
	else:
		var entry:Dictionary=drag.get("entry",{})
		var d:=floor_span(drag.sku,int(drag.rotation),entry)
		var x:=int(drag.entry.x) if stay else roundi(g.x*2-d.x*.5)
		var y:=int(drag.entry.y) if stay else roundi(g.z*2-d.y*.5)
		r=Rect2(Vector2(x,y),d)
		preview={"id":drag.ref,"x":x,"y":y,"rotation":drag.rotation}
		Room.center_furniture(ghost,Vector3(r.get_center().x,0,r.get_center().y)*.5)
		ok=clear_floor(preview,r)
		if ok and (drag.sku in BAR_PARTS or plan.objects.any(func(o):return o.definitionId in ["bar-seat","bar-pair"])):
			reason=_bar_issue(r)
		drag.span=d*.5
		if drag.ref=="":
			preview.definitionId=drag.sku
			if entry.has("offerId"):
				preview.offerId=entry.offerId
				preview.rank=entry.rank
			if entry.get("stock")==0:reason="Sold out"
		if drag.ref=="" or int(entry.get("level",0))!=draft.level:
			if plan.has("objectLimit") and plan.objects.size()>=plan.objectLimit:reason="Indoor limit reached"
	if drag.cost>plan.treasuryCents:reason="Insufficient funds"
	if iso.eye_view:
		var feet:Vector2=walk.motion.position*(.5 if drag.slot=="outdoor" else 1.)
		if r.grow(.2 if drag.slot=="outdoor" else .4).has_point(feet):reason="Step away from this spot"
		if walk.aim_issue:
			reason=walk.aim_issue
			if walk.pitch>-.2:ghost.position=iso.lens.position-iso.lens.basis.z*2.-Vector3.UP*.8
	ghost.visible=iso.eye_view or Rect2(Vector2.ZERO,size).has_point(pos) or stay
	ok=ok and not reason and ghost.visible
	if ok and preview.has("offerId"):fit.inspect(drag.entry,Rect2i(r),int(drag.rotation))
	var overlay_tint:=invalid_tint if not ok else warning_tint if _access_warning() else valid_tint
	for part in ghost_parts:part.material_overlay=overlay_tint

func _access_warning() -> bool:
	return ok and preview.has("offerId") and fit.warning

func purchase_quote() -> String:
	var line:="Reward" if drag.entry.get("owned") else cash(drag.cost)
	var left:int=plan.treasuryCents-drag.cost
	line+="   ·   "+cash(absi(left))+(" left" if left>=0 else " short")
	var shop:Dictionary=plan.get("equipmentShop",{})
	if shop.has("monthlyCents"):
		line+="   ·   Est. upkeep "+cash(shop.monthlyCents+drag.entry.get("upkeepCents",0))+"/mo"
	return line

func draw_purchase() -> void:
	if not drag or not ghost or not ghost.visible or not preview.has("offerId"):return
	var cx:=size.x*.5
	var y:=78. if iso.eye_view or size.x>=1020 else 145.
	var width:=minf(size.x-30.,470.)
	var access:=ok and not fit.status.is_empty()
	var tint:=RED if not ok else GOLD if fit.warning else MINT
	box(Rect2(cx-width*.5,y-17,width,54 if access else 34),Color("0c201ef5"),9,tint)
	text_at(Vector2(cx,y),purchase_quote(),14,PALE,width-12)
	if access:
		text_at(Vector2(cx,y+20),fit.status+("   ·   Rotate or move" if fit.warning and not fit.cut_off else ""),13,tint,width-12)
		if not iso.eye_view:
			for point in fit.marks:
				var p:=grid_pixel(point)
				draw_circle(p,6.,INK,true,-1.,true)
				draw_circle(p,4.,MINT if fit.marks[point] else RED,true,-1.,true)

func finish_drag() -> void:
	if ok:apply_edit("lot" if drag.slot=="outdoor" else "place" if drag.ref=="" else "move",preview)
	elif not iso.eye_view:
		var issue:=reason if reason else "Choose open space"
		cancel()
		say(issue+". No charge.")

func draw_first_person() -> void:
	var center:=size*.5
	var location:="Indoors" if walk.indoors() else "Patio"
	var hint:="Click to look around"
	var color:=PALE
	if pending:hint="Saving…"
	elif drag:
		var item:String=catalog[drag.sku].name if drag.slot=="indoor" else item_for(drag.sku).name
		color=RED if not ok else GOLD if _access_warning() else MINT
		var action:=reason if reason else "Blocked"
		if ok:
			action="Click to place"+("   ·   "+cash(drag.cost) if drag.cost and not preview.has("offerId") else "")
		hint=item+"   ·   "+action
	elif expiry>elapsed:hint=status
	elif walk.looking:
		var target_piece:=walk.pick()
		if target_piece:
			var item:String=catalog[target_piece.sku].name if target_piece.slot=="indoor" else item_for(target_piece.sku).name
			hint=item+"   ·   Click to pick up"
			color=MINT
		else:hint="Aim at a piece or press Tab to choose from the catalog"
	if not walk.looking and drag:hint="Click the view to resume placement"
	if draft.level:
		location="Floor %d   ·   Indoors"%(draft.level+1)
	else:location+=Bindings.hint("   ·   G to switch")
	box(Rect2(14,14,210,37),INK,10)
	text_at(Vector2(119,32),location,13,GOLD,205.)
	var mode:="Tab   ·   Catalog" if walk.looking else "Tab   ·   Mouse look"
	box(Rect2(size.x-184,14,170,37),INK,10)
	text_at(Vector2(size.x-99,32),mode,14,PALE,165.)
	if walk.looking:
		draw_circle(center,7.,Color("102c2bd6"),true,-1,true)
		draw_circle(center,4.,color,true,-1,true)
	var span:=minf(660.,size.x-28.)
	var y:=size.y-50.
	box(Rect2(center.x-span*.5,y-37.,span,75),Color("102c2bf5"),16,color)
	text_at(Vector2(center.x,y-14.),hint,16,color,span-16.)
	var help:=Bindings.hint("WASD   Move       Mouse   Look       V   Overhead view")
	if drag:help=Bindings.hint("WASD   Move       Wheel   Rotate       Right click / Esc   Cancel")
	text_at(Vector2(center.x,y+14.),help,14,PALE,span-16.)
	if choices:draw_ring()

func first_person_input(event:InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		if Bindings.code(event)==KEY_V:
			toggle_view()
			return true
		if not iso.eye_view:return false
		match Bindings.code(event):
			KEY_B,KEY_TAB:
				if not choices:walk.capture(not walk.looking)
			KEY_G:
				if not choices:jump_to(walk.indoors())
			KEY_ESCAPE:
				if drag or choices:cancel()
				elif walk.looking:walk.capture(false)
				else:toggle_view()
			_:return false
		return true
	if not iso.eye_view or not walk.looking:return false
	if event is InputEventMouseMotion:
		walk.look(event.relative)
		if drag:refresh_drag(size*.5)
		return true
	if not event is InputEventMouseButton:return false
	if not event.pressed:return true
	match event.button_index:
		MOUSE_BUTTON_RIGHT:
			if drag:cancel()
			else:walk.capture(false)
		MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP:
			if drag:rotate_held(1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1)
		MOUSE_BUTTON_LEFT:
			if drag:
				refresh_drag(size*.5)
				finish_drag()
			else:
				var hit:=walk.pick()
				if hit:begin_drag(hit,false)
	return true

func rotate_held(step:int) -> void:
	if not drag or pending or (blocked.is_valid() and blocked.call()):return
	drag.rotation=posmod(int(drag.rotation)+90*step,360)
	refresh_drag(size*.5 if iso.eye_view else pointer)

func _draw() -> void:
	if plan.is_empty() or not is_instance_valid(iso):return
	if iso.eye_view:
		draw_first_person()
		draw_purchase()
		return
	rebuild_pins()
	hover={} if choices or drag or brush else hit_at(pointer)
	draw_work()
	surroundings.draw_on(self)
	if snap_visible and not drag and not brush:
		for b in plan.parking:
			if b.blocked or b.space:continue
			var poly:=shape(Vector3(b.x,0,iso.street+4.3),3.85,8.35)
			for n in 4:draw_dashed_line(poly[n],poly[(n+1)%4],Color("e9e4c980"),1.5,7.,true,true)
		draw_pins()
	elif hover:stroke_object(hover)
	if drag and ghost and ghost.visible:
		outline(shape(ghost.position,drag.span.x,drag.span.y),RED if not ok else GOLD if _access_warning() else MINT,3.)
		if drag.sku in BAR_PARTS:
			var labels:=["Mix","Pickup"] if drag.sku=="bar-well" else ["Serve","Guests"]
			for side in [1,-1]:
				var p:=at(iso.room.to_local(ghost.to_global(Vector3(0,.03,.82*side))))
				var color:=MINT if side==1 else GOLD
				box(Rect2(p-Vector2(35,13),Vector2(70,26)),INK,7,color)
				text_at(p,labels[0 if side==1 else 1],14,color,68.)
	draw_toolbar()
	draw_purchase()
	if choices:draw_ring()

func _gui_input(event: InputEvent) -> void:
	if plan.is_empty() or pending:return
	if drag and not iso.eye_view and not catalog_drag and not dragging_mouse and event is InputEventMouse:
		for step in [-1,1]:
			if rotation_button(step).has_point(event.position):
				if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
					if event.pressed:rotate_held(step)
					return
				if event is InputEventMouseMotion:return
	if event is InputEventMouse:pointer=event.position
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:
		cancel()
		return
	if choices:
		if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
			for i in mini(hits.size(),choices.size()):
				if hits[i].has_point(pointer):
					action_choice(choices[i])
					return
			cancel()
		return
	if iso.eye_view:
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:walk.capture(true)
		return
	if catalog_drag:return
	if iso.camera_input(event):
		frame()
		if stroke:update_stroke(pointer)
		if drag:refresh_drag(pointer)
		return
	if event is InputEventMouseMotion:
		if stroke or brush in STAMPS:
			update_stroke(pointer)
			return
		if held and pointer.distance_to(origin)>6:
			if held.slot in ["outdoor","indoor"]:begin_drag(held,true)
			elif held.slot in ["east","south"]:start_expansion(held.slot)
		if drag:refresh_drag(pointer)
		return
	if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT:return
	if drag:
		if event.pressed!=dragging_mouse:
			refresh_drag(pointer)
			finish_drag()
		return
	if not event.pressed and stroke:
		if brush in STAMPS and not stamp_pressed:return
		stamp_pressed=false
		update_stroke(pointer)
		finish_stroke()
		return
	if event.pressed:
		origin=pointer
		for button in buttons:
			if not button.rect.has_point(pointer):continue
			if button.locked:return
			match button.action:
				"focus":
					iso.zoom=clampf(maxf(iso.map_size.x/iso.site_width,iso.map_size.y/iso.site_depth)*.94,.25,1.)
					iso.pan=Vector3(iso.map_size.x*.5,1.27,iso.map_size.y*.5)-iso.focus
					frame()
				"pins":snap_visible=not snap_visible
				"left","right","reset":
					if brush=="bay" and button.action!="reset":
						bay_turn=posmod(bay_turn+(-90 if button.action=="left" else 90),360)
						update_stroke(pointer)
						return
					iso.key_input(KEY_HOME if button.action=="reset" else KEY_Q if button.action=="left" else KEY_E)
					frame()
			return
		if brush:
			stamp_pressed=brush in STAMPS
			room_fill=event.shift_pressed and brush in ["floor","wall"]
			room_selection={}
			if Rect2(Vector2.ZERO,Vector2(plan.width,plan.height)).grow(.22).has_point(floor_grid(pointer)):update_stroke(pointer)
			else:say("Start inside the building")
			return
		held=hit_at(pointer)
	elif held:
		var hit:=held
		held={}
		if hit.slot in ["east","south"]:
			if pointer.distance_to(origin)>6:
				start_expansion(hit.slot)
				finish_stroke()
			else:say("Drag the arrow outward to expand")
		elif hit.slot=="outdoor" and hit.ref=="":place_ring(hit,item_for(hit.sku))
		else:place_ring(hit)

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not plan:return
	if blocked.is_valid() and blocked.call():
		walk.capture(false)
		return
	if pending:
		if walk.looking and (event is InputEventMouse or event.is_action_pressed("ui_cancel")):
			if event.is_action_pressed("ui_cancel"):walk.capture(false)
			get_viewport().set_input_as_handled()
		return
	var focus:=get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:return
	if event is InputEventKey and event.pressed and not event.echo and event.is_command_or_control_pressed():
		if not History.shortcut(event,save_plan,history):return
		get_viewport().set_input_as_handled()
		return
	if first_person_input(event):
		get_viewport().set_input_as_handled()
		return
	if iso.eye_view:return
	if catalog_drag and event is InputEventMouse:
		pointer=get_global_transform_with_canvas().affine_inverse()*event.position
		refresh_drag(pointer)
		if event is InputEventMouseButton:
			if not event.pressed and event.button_index==MOUSE_BUTTON_LEFT:finish_drag()
			elif event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:cancel()
		return
	if not event is InputEventKey or not event.pressed or event.echo:return
	if event.keycode==KEY_ESCAPE and (choices or drag or held or brush):
		cancel()
		get_viewport().set_input_as_handled()
	elif brush=="bay" and Bindings.code(event) in [KEY_Q,KEY_E]:
		bay_turn=posmod(bay_turn+(-90 if Bindings.code(event)==KEY_Q else 90),360)
		update_stroke(pointer)
		get_viewport().set_input_as_handled()
	elif Bindings.code(event) in [KEY_Q,KEY_E,KEY_HOME] and not choices and not stroke:
		iso.key_input(Bindings.code(event))
		frame()
		if drag:refresh_drag(pointer)
		get_viewport().set_input_as_handled()
