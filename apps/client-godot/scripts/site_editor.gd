extends Control
## Pointer-driven construction. The server validates dimensions, swaps and spending.
const Room=preload("res://scripts/iso_room.gd")
const INK=Color("102c2b")
const PALE=Color("f4eee0")
const MINT=Color("70e3bd")
const GOLD=Color("ffc267")
const RED=Color("ff8670")
const FRONT=["space","front","side"]
const LABELS={"clear":"Clear land","build":"First room","space":"Marking","front":"Wheel stop","side":"Side fitting","tabletop":"Tabletop","outdoor":"Patio","indoor":"Furniture","east":"East wing","south":"South wing"}
signal edit(action: String,payload: Dictionary)
var iso:=Room.new()
var plan: Dictionary={}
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
	visibility_changed.connect(cancel)

func apply_layout(data: Dictionary,furniture: Array) -> void:
	cancel()
	pending=false
	plan=data
	if catalog.is_empty():
		for item in furniture:catalog[item.id]=item
	iso.update_snapshot({"layout":data,"restaurant":{"frontage":data.frontage}})
	frame()
	queue_redraw()

func frame() -> void:
	iso.refresh_camera()
	if size.y<1:return
	# Reserve room on screen for the tool tray and lot controls.
	iso.lens.size*=size.y/maxf(size.y-90.,250.)
	var shift:=iso.on_floor(size*.5+Vector2(0,30))-iso.on_floor(size*.5)
	iso.lens.position+=shift

func _notification(what: int) -> void:
	if what==NOTIFICATION_RESIZED and is_node_ready():frame.call_deferred()

func _process(dt: float) -> void:
	if not is_visible_in_tree():return
	elapsed+=dt
	queue_redraw()

func cancel() -> void:
	if is_instance_valid(ghost):ghost.free()
	ghost=null
	choices=[]
	target={}
	drag={}
	held={}
	preview={}
	dragging_mouse=false
	ok=false

func say(message: String) -> void:
	status=message
	expiry=elapsed+3.5

func apply_edit(action: String,data: Dictionary) -> void:
	if pending:return
	cancel()
	pending=true
	edit.emit(action,data)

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
	return "$"+String.num(cents/100.,0 if int(cents)%100==0 else 2)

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
				points.append(at(node.to_global(span*Vector3(a,b,c))))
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
		pin(Vector3(b.x,.02,z+(7.93 if b.space else 4.6)),"space",int(b.index),b.space)
		if b.space:
			pin(Vector3(b.x,.14,z+b.frontZ),"front",int(b.index),b.front)
			pin(Vector3(b.sideX,.34,z+b.frontZ),"side",int(b.index),b.side)
	for obj in plan.objects:
		if obj.has("tabletop") and iso.placed.has(obj.id):
			pin(iso.placed[obj.id].global_position+Vector3.UP*(obj.tabletop.height+.14),"tabletop",obj.id,obj.tabletop.sku)
	if plan.width==0:
		pin(Vector3(2.,0,2.),"build",0,"")
		return
	if plan.width<plan.lot.width:pin(Vector3(iso.map_size.x+.35,.14,iso.map_size.y*.5),"east",0,"")
	if plan.height+2<plan.lot.height:pin(Vector3(iso.map_size.x*.31,.08,iso.map_size.y+.39),"south",0,"")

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
		var def: Dictionary=catalog[obj.definitionId]
		var d:=Vector2(def.width,def.height)
		if int(obj.rotation)%180:d=Vector2(d.y,d.x)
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
	var hit:=object_hit(pos)
	if hit:return hit
	if snap_visible:
		var p:=ground(pos)
		for a in pins:
			if a.slot=="space" and absf(p.x-plan.parking[a.ref].x)<1.96 and p.z>iso.street+1.1 and p.z<iso.street+8.45:
				return a
	return {}

func stroke_object(hit: Dictionary) -> void:
	var key: String=str(hit.ref)+"/"+hit.slot
	match hit.slot:
		"space":
			outline(shape(Vector3(plan.parking[hit.ref].x,.03,iso.street+4.74),3.9,7.37),GOLD)
		"indoor":
			var entry: Dictionary=iso.library.index[iso.ids[hit.sku]]
			silhouette(iso.placed[hit.ref],Vector3(entry.footprint[0]*.5,entry.max[2],entry.footprint[1]*.5),MINT)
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

func draw_toolbar() -> void:
	buttons=[]
	var cx:=size.x*.5
	var y:=size.y-87.
	var count:=0
	for b in plan.parking:
		if b.space:count+=1
	box(Rect2(12,12,258,77 if plan.has("kitchen") else 56),INK,9,Color("527269"))
	text_at(Vector2(141,29),"%s   ·   %d m²"%[plan.lot.name,plan.lot.width*plan.lot.height/4],14,GOLD,246)
	text_at(Vector2(141,50),"Building %d m²    ·    %d bays    ·    %s / shift"%[plan.width*plan.height/4,count,cash(plan.lot.upkeepCents)],12,PALE,248)
	if plan.has("kitchen"):
		var kitchen: Dictionary=plan.kitchen
		var label: String="%d shared burners"%kitchen.capacity
		if kitchen.disabled:label+="    ·    %d offline"%kitchen.disabled
		elif not kitchen.capacity:label="Install a range or griddle to sear"
		text_at(Vector2(141,70),label,13,MINT if kitchen.capacity else GOLD,248)
	button_at(Rect2(size.x-276,12,113,36),"Anchors","pins",snap_visible)
	button_at(Rect2(size.x-158,12,43,36),"↶","left")
	button_at(Rect2(size.x-110,12,43,36),"↷","right")
	button_at(Rect2(size.x-62,12,46,36),"Fit","reset")
	var hint: String="Click a ring   ·   Drag to move   ·   Wheel to zoom"
	if hover:
		var label: String=LABELS[hover.slot]
		if hover.slot=="clear":label=hover.ob.kind+"   ·   Clear for "+cash(hover.ob.costCents)
		elif hover.slot=="indoor":
			var item: Dictionary=catalog[hover.sku]
			label=item.name+("   ·   %d shared burners"%item.burners if item.get("burners") else "   ·   Drag or click")
		elif hover.sku:label=item_for(hover.sku).name+"   ·   Click to change"
		elif hover.slot in FRONT:label="Bay %d   /   %s"%[hover.ref+1,label]
		hint=label
	if drag:hint="Drop to place   ·   R turns   ·   Esc cancels" if ok else "Blocked   ·   R turns   ·   Esc cancels"
	if expiry>elapsed:hint=status
	if pending:hint="Saving…"
	var width:=minf(size.x-559.,470.)
	if width>170:
		box(Rect2(cx-width*.5,13,width,34),Color("0c201ef5"),9)
		text_at(Vector2(cx,30),hint,13,MINT if not drag or ok else RED,width-12)
	var stride:=minf(128,(size.x-38)/6.)
	var start:=cx-stride*3.
	box(Rect2(start-6,y-7,6*stride+12,93),Color("0a211ff7"),14,Color("355451"))
	for i in tray.size():
		var item: Dictionary=tray[i]
		var r:=Rect2(start+i*stride+3,y,stride-6,78)
		var hot:=r.has_point(pointer)
		var v: Dictionary=item.variants[0]
		box(r,PALE,9,GOLD if hot else Color.TRANSPARENT)
		thumbnail(item,0,Rect2(r.get_center().x-27,y+1,54,44))
		text_at(r.get_center()+Vector2(0,13),item.name,12,INK,r.size.x)
		text_at(r.get_center()+Vector2(0,29),cash(v.priceCents),12,Color("336263"),r.size.x)
		buttons.append({"rect":r,"action":"prop","item":item,"locked":false})
		if hot:
			var label: String="Drag to place   ·   Click for styles"
			var x:=clampf(r.get_center().x,129,size.x-129)
			box(Rect2(x-121,y-40,242,28),INK)
			text_at(Vector2(x,y-26),label,13,PALE,232)

func place_ring(hit: Dictionary,group: Dictionary={}) -> void:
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
	elif slot in ["east","south"]:
		for n in [1,2,4,8]:
			var cost: int=n*plan.lot.buildRate*(plan.height if slot=="east" else plan.width)
			choices.append({"title":"+%.1f m"%(n*.5),"sub":cash(cost),"action":"extend","value":n,"locked":cost>plan.treasuryCents or not room_ok(plan.width+(n if slot=="east" else 0),plan.height+(n if slot=="south" else 0))})
	elif slot=="indoor":
		choices=[{"title":"Move","action":"move"},{"title":"Turn 90°","action":"turn"}]
		if hit.entry.has("tabletop"):choices.append({"title":"Tabletop","action":"tabletop"})
		choices.append({"title":"Sell","sub":"40% less wear","action":"sell"})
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
			if item.get("socket","")==("bay" if slot=="space" else slot):allowed.append(item)
		if allowed.size()==1:
			place_ring(hit,allowed[0])
			return
		for item in allowed:
			choices.append({"title":item.name.replace(" parking bay"," bay"),"sub":"From "+cash(item.variants[0].priceCents),"item":item,"index":0,"action":"family"})
		if hit.sku and can_remove():choices.append({"title":"Remove","sub":"No refund","action":"remove"})
	if choices.is_empty():cancel()

func can_remove() -> bool:
	if target.slot!="space":return true
	var bay: Dictionary=plan.parking[target.ref]
	return not (bay.vehicle or bay.front or bay.side)

func draw_ring() -> void:
	hits=[]
	draw_rect(Rect2(Vector2.ZERO,size),Color("041c1a82"))
	var focus: Vector2=target.point
	if centre.distance_to(focus)>42:
		draw_line(focus,centre,GOLD,2,true)
		draw_circle(focus,6,GOLD)
	draw_circle(centre,131,Color("0a2321e0"),true,-1,true)
	draw_arc(centre,117,0,TAU,100,Color("619489"),2.,true)
	var label: String=LABELS[target.slot]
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
			var detail:="Form %d     Function %d     Upkeep %s / shift"%[stats.form,stats.function,cash(stats.upkeepCents)]
			box(Rect2(size.x*.5-180,6,360,34),INK)
			text_at(Vector2(size.x*.5,23),detail,14,GOLD,350)

func action_choice(opt: Dictionary) -> void:
	if opt.get("locked",false):return
	var slot: String=target.slot
	var key: String=target.sku
	var ref: Variant=target.ref
	match opt.action:
		"clear":apply_edit("lot",{"action":"clear","id":ref})
		"build":apply_edit("expand",{"width":opt.value[0],"height":opt.value[1]})
		"extend":apply_edit("expand",{"addWidth":opt.value if slot=="east" else 0,"addHeight":opt.value if slot=="south" else 0})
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
		"sell":apply_edit("sell",{"id":ref})
		"fit","remove":
			var payload:={"sku":opt.get("sku",""),"replaceSku":key,"remove":opt.action=="remove"}
			if slot in FRONT:
				payload.merge({"bay":ref,"slot":slot})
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
	if w>plan.lot.width or h>plan.lot.height-2:return false
	for ob in plan.lot.obstacles:
		if ob.x-ob.span*.5<w*.5+.4 and ob.z-ob.span*.5<h*.5+.95:return false
	for b in plan.parking:
		if b.space and w>b.index*8 and h*.5>iso.street:return false
	for obj in plan.outside:
		var r:=outdoor_rect(obj)
		if r.position.x<w*.5+.4 and r.position.y<h*.5+.95:return false
	return true

func outdoor_rect(o: Dictionary) -> Rect2:
	var d: Array=item_for(o.sku).ground
	var span:=Vector2(d[0],d[1]) if int(o.rotation)%180==0 else Vector2(d[1],d[0])
	return Rect2(Vector2(o.x,o.z)-span*.5,span)

func clear_ground(payload: Dictionary,r: Rect2) -> bool:
	if not Rect2(0,0,iso.site_width,iso.site_depth).encloses(r):return false
	for ob in plan.lot.obstacles:
		if r.intersects(Rect2(ob.x-ob.span*.5,ob.z-ob.span*.5,ob.span,ob.span)):return false
	if plan.width and r.position.x<iso.map_size.x+.4 and r.position.y<iso.map_size.y+.95:return false
	for b in plan.parking:
		if b.space and r.intersects(Rect2(b.index*4.,iso.street,4.,8.6)):return false
	for obj in plan.outside:
		if obj.id!=payload.id and r.intersects(outdoor_rect(obj)):return false
	return true

func floor_span(id: String,turn: int) -> Vector2:
	var def: Dictionary=catalog[id]
	return Vector2(def.height,def.width) if turn%180 else Vector2(def.width,def.height)

func clear_floor(payload: Dictionary,r: Rect2) -> bool:
	if not Rect2(0,0,plan.width,plan.height).encloses(r):return false
	for o in plan.objects:
		if o.id==payload.id:continue
		if r.intersects(Rect2(Vector2(o.x,o.y),floor_span(o.definitionId,int(o.rotation)))):return false
	for c in plan.connections:
		if r.has_point(Vector2(c.x,c.y)) or r.has_point(Vector2(c.nx,c.ny)):return false
	return true

func begin_drag(hit: Dictionary,by_mouse: bool) -> void:
	cancel()
	drag=hit.duplicate(true)
	drag.rotation=int(drag.get("entry",{}).get("rotation",0))
	dragging_mouse=by_mouse
	if drag.slot=="outdoor":
		ghost=iso.mounted_art(iso.room,drag.sku,Vector3.ZERO)
	else:
		ghost=iso.placed[drag.ref].duplicate()
		iso.room.add_child(ghost)
	refresh_drag(pointer)

func refresh_drag(pos: Vector2,stay:=false) -> void:
	var g:=ground(pos)
	var r: Rect2
	ghost.rotation.y=-deg_to_rad(drag.rotation)
	if drag.slot=="outdoor":
		var x: float=drag.entry.x if stay else snappedf(g.x,.25)
		var z: float=drag.entry.z if stay else snappedf(g.z,.25)
		preview={"action":"place" if drag.ref=="" else "move","id":drag.ref,"sku":drag.sku,"x":x,"z":z,"rotation":drag.rotation}
		r=outdoor_rect(preview)
		ghost.position=Vector3(x,-.029,z)
		ok=clear_ground(preview,r)
		if drag.ref=="":
			var item: Dictionary=item_for(drag.sku)
			ok=ok and item.variants[iso.supply_index[drag.sku].index].priceCents<=plan.treasuryCents
		drag.span=r.size
	else:
		var d:=floor_span(drag.sku,int(drag.rotation))
		var x:=int(drag.entry.x) if stay else roundi(g.x*2-d.x*.5)
		var y:=int(drag.entry.y) if stay else roundi(g.z*2-d.y*.5)
		r=Rect2(Vector2(x,y),d)
		preview={"id":drag.ref,"x":x,"y":y,"rotation":drag.rotation}
		ghost.position=Vector3(r.get_center().x,0,r.get_center().y)*.5
		ok=clear_floor(preview,r)
		drag.span=d*.5
	if not stay and (pos.y>=size.y-95 or not Rect2(Vector2.ZERO,size).has_point(pos)):ok=false
	ghost.visible=pos.y<size.y-88 or stay

func finish_drag() -> void:
	if ok:apply_edit("lot" if drag.slot=="outdoor" else "move",preview)
	else:
		cancel()
		say("Choose open ground. No charge.")

func _draw() -> void:
	if plan.is_empty() or not is_instance_valid(iso):return
	rebuild_pins()
	hover={} if choices or drag or pointer.y>size.y-94 else hit_at(pointer)
	if snap_visible and not drag:
		for b in plan.parking:
			if b.blocked or b.space:continue
			var poly:=shape(Vector3(b.x,0,iso.street+4.3),3.85,8.35)
			for n in 4:draw_dashed_line(poly[n],poly[(n+1)%4],Color("e9e4c980"),1.5,7.,true,true)
		draw_pins()
	elif hover:stroke_object(hover)
	if drag and ghost and ghost.visible:
		outline(shape(ghost.position,drag.span.x,drag.span.y),MINT if ok else RED,3.)
	draw_toolbar()
	if choices:draw_ring()

func _gui_input(event: InputEvent) -> void:
	if plan.is_empty() or pending:return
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
	if iso.camera_input(event):
		frame()
		if drag:refresh_drag(pointer)
		return
	if event is InputEventMouseMotion:
		if held and pointer.distance_to(origin)>6:
			if held.slot in ["outdoor","indoor"]:begin_drag(held,true)
		if drag:refresh_drag(pointer)
		return
	if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT:return
	if drag:
		if event.pressed!=dragging_mouse:
			refresh_drag(pointer)
			finish_drag()
		return
	if event.pressed:
		origin=pointer
		for button in buttons:
			if not button.rect.has_point(pointer):continue
			match button.action:
				"pins":snap_visible=not snap_visible
				"left","right","reset":
					iso.key_input(KEY_HOME if button.action=="reset" else KEY_Q if button.action=="left" else KEY_E)
					frame()
				"prop":
					held={"slot":"outdoor","sku":button.item.variants[0].key,"ref":"","point":pointer}
			return
		held=hit_at(pointer)
	elif held:
		var hit:=held
		held={}
		if hit.slot=="outdoor" and hit.ref=="":place_ring(hit,item_for(hit.sku))
		else:place_ring(hit)

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo:return
	if event.keycode==KEY_ESCAPE and (choices or drag or held):
		cancel()
		get_viewport().set_input_as_handled()
	elif event.keycode==KEY_R and drag:
		drag.rotation=(int(drag.rotation)+90)%360
		refresh_drag(pointer)
		get_viewport().set_input_as_handled()
	elif event.keycode in [KEY_Q,KEY_E,KEY_HOME] and not choices:
		iso.key_input(event.keycode)
		frame()
		if drag:refresh_drag(pointer)
		get_viewport().set_input_as_handled()
