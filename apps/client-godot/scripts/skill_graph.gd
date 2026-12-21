extends Control
## A single map, drawn on demand. Links describe neighbors, never purchase gates.
const UI=preload("res://scripts/atlas_ui.gd")
const COLORS:=[Color("7cedcc"),Color("ffae84"),Color("92c7ff"),Color("f6d780"),Color("ddadff"),Color("a5df84"),Color("fe9caf")]
const RADII:={"tiny":10.,"small":14.,"large":21.,"ornate":23.,"active":19.,"passive":17.}
const SLOTS:=[Vector2.ZERO,Vector2(1,0),Vector2(.5,1),Vector2(-.5,1),Vector2(-1,0),Vector2(-.5,-1),Vector2(.5,-1)]
const OFFSET:=[Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]
const PAPER:=Color("ebf5fd")
const INK:=Color("0c1b30")
const GAP:=Vector2(780,690)
const HALF:=Vector2(370,325)
const TOP_ZOOM:=2.3
signal picked(id:String)
signal focused(id:String)
signal zoomed
var zones:Dictionary={}
var stars:Dictionary={}
var lines:Array[Array]=[]
var bounds:=Rect2()
var center:=Vector2.ZERO
var zoom:=1.
var min_zoom:=.26
var selected:=""
var hover:=""
var dragging:=false
var moved:=false
var down:Vector2
var anchor:Vector2
var bold:=UI.font(770)
var caption:=UI.font(680)

func setup(groups:Dictionary,titles:Dictionary)->void:
	clip_contents=true
	focus_mode=FOCUS_ALL
	mouse_default_cursor_shape=CURSOR_POINTING_HAND
	mouse_exited.connect(_leave)
	visibility_changed.connect(_leave)
	for role in groups:
		var index:=zones.size()
		var origin:Vector2=SLOTS[index]*GAP
		var zone:={"pos":origin,"tint":COLORS[index],"label":titles[role],"rings":[],"ids":[]}
		zones[role]=zone
		bounds=bounds.merge(Rect2(origin-HALF,2.*HALF))
		for group in groups[role]:
			var pos:Vector2=origin+OFFSET[zone.rings.size()]*Vector2(218,182)
			var ids:Array[String]=[]
			var count:int=group.perks.size()
			var radius:=clampf(count*9.4,94.,112.)
			for perk in group.perks:
				var angle:float=TAU*ids.size()/count-PI*.5
				var point:=pos+Vector2.from_angle(angle)*radius
				var tier:String=perk.get("tier","active" if perk.get("active",false) else "passive")
				stars[perk.id]={"pos":point,"group":group,"tier":tier,"r":RADII[tier],"tint":zone.tint,"index":ids.size(),"mark":str(perk.label).left(1)}
				ids.append(perk.id)
			for i in ids.size():lines.append([ids[i-1],ids[i]])
			zone.rings.append({"pos":pos,"ids":ids,"group":group,"radius":radius})
			zone.ids.append_array(ids)
		for i in zone.rings.size():
			_join(zone.rings[i-1],zone.rings[i])
		# Prongs from the central hub and an outer circuit connect all seven roles.
		if index>0:_join(zones[groups.keys()[0]],zone)
		if index>1:_join(zones[groups.keys()[index-1]],zone)
	if zones.size()==7:_join(zones[groups.keys()[1]],zones[groups.keys()[6]])
	min_zoom=minf(size.x/bounds.size.x,size.y/bounds.size.y)

func _join(a:Dictionary,b:Dictionary)->void:
	var middle:Vector2=(a.pos+b.pos)*.5
	lines.append([_nearest(a.ids,middle),_nearest(b.ids,middle)])

func _nearest(ids:Array,pos:Vector2)->String:
	var best:=""
	var distance:=INF
	for id in ids:
		var d:float=stars[id].pos.distance_squared_to(pos)
		if d<distance:
			distance=d
			best=id
	return best

func perk_for(id:String)->Dictionary:
	var star:Dictionary=stars[id]
	return star.group.perks[star.index]

func screen(point:Vector2)->Vector2:
	return size*.5+(point-center)*zoom

func _move(target:Vector2,scale_to:float)->void:
	zoom=clampf(scale_to,min_zoom,TOP_ZOOM)
	var half:=size*.5/zoom
	var limit:=bounds.end-half*.55
	var min_limit:=bounds.position+half*.55
	center=target.clamp(min_limit.min(limit),limit.max(min_limit)) if zoom>min_zoom else bounds.get_center()
	_set_hover("")
	zoomed.emit()
	queue_redraw()

func fit()->void:
	_move(bounds.get_center(),min_zoom)

func focus_role(id:String)->void:
	_move(zones[id].pos,minf(size.x/HALF.x,size.y/HALF.y)*.5)

func focus_skill(id:String)->void:
	_move(stars[id].pos,maxf(zoom,1.35))

func magnify(factor:float,at:=size*.5)->void:
	var next:=clampf(zoom*factor,min_zoom,TOP_ZOOM)
	_move(center+(at-size*.5)*(1./zoom-1./next),next)

func _leave()->void:
	dragging=false
	_set_hover("")

func _set_hover(id:String)->void:
	if hover==id:return
	hover=id
	queue_redraw()

func _hit(at:Vector2)->String:
	var pos:=center+(at-size*.5)/zoom
	for zone in zones.values():
		if not Rect2(zone.pos-HALF,2.*HALF).has_point(pos):continue
		var id:=_nearest(zone.ids,pos)
		if not id.is_empty() and stars[id].pos.distance_to(pos)<=maxf(stars[id].r+5.,7./zoom):return id
	return ""

func _navigate(axis:Vector2)->void:
	var start:Vector2=stars[selected].pos
	var next:=""
	var best:=INF
	for id in stars:
		var offset:Vector2=stars[id].pos-start
		if axis.dot(offset)<4.:continue
		var cost:=offset.length()+absf(offset.cross(axis))*2.8
		if cost<best:
			next=id
			best=cost
	if next.is_empty():return
	picked.emit(next)
	if not Rect2(Vector2.ZERO,size).grow(-42).has_point(screen(stars[next].pos)):_move(stars[next].pos,zoom)

func _gui_input(event:InputEvent)->void:
	if event is InputEventKey and event.pressed:
		var directions:={KEY_LEFT:Vector2.LEFT,KEY_RIGHT:Vector2.RIGHT,KEY_UP:Vector2.UP,KEY_DOWN:Vector2.DOWN}
		if event.keycode in directions:_navigate(directions[event.keycode])
		elif event.keycode==KEY_HOME:fit()
		elif event.keycode in [KEY_PLUS,KEY_EQUAL,KEY_KP_ADD]:magnify(1.22)
		elif event.keycode in [KEY_MINUS,KEY_KP_SUBTRACT]:magnify(1./1.22)
		elif event.keycode==KEY_ENTER:focus_skill(selected)
		else:return
	elif event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			if event.pressed:magnify(1.22 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1./1.22,event.position)
		elif event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_MIDDLE]:
			if event.pressed:
				grab_focus()
				down=event.position
				anchor=center
				dragging=true
				moved=false
			elif dragging:
				dragging=false
				if not moved and event.button_index==MOUSE_BUTTON_LEFT:
					var id:=_hit(event.position)
					if id:
						picked.emit(id)
						if zoom<.56:focus_role(stars[id].group.role)
					else:
						for role in zones:
							if _plate(zones[role]).has_point(event.position):
								focused.emit(role)
								break
		else:return
	elif event is InputEventMouseMotion:
		if dragging and (moved or down.distance_to(event.position)>4.):
			moved=true
			_move(anchor+(down-event.position)/zoom,zoom)
		else:_set_hover(_hit(event.position))
	else:return
	accept_event()

func _plate(zone:Dictionary)->Rect2:
	var w:=bold.get_string_size(zone.label,HORIZONTAL_ALIGNMENT_LEFT,-1,13 if zoom<.5 else 16).x+24.
	var h:=20. if zoom<.5 else 30.
	return Rect2(screen(zone.pos)-Vector2(w,h)*.5,Vector2(w,h))

func _centered(pos:Vector2,value:String,pt:int,color:Color,face:Font=bold)->void:
	var width:=face.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
	draw_string(face,(pos+Vector2(-.5*width,(face.get_ascent(pt)-face.get_descent(pt))*.5)).round(),value,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,color)

func _draw()->void:
	draw_rect(Rect2(Vector2.ZERO,size),INK)
	var canvas:=Rect2(Vector2.ZERO,size).grow(50)
	# Faint guide dots make dragging and distance legible without a texture.
	var step:=maxf(22.,zoom*41.)
	var drift:=screen(Vector2.ZERO).posmod(step)
	for row in ceili(size.y/step):
		for col in ceili(size.x/step):
			draw_circle(drift+Vector2(col,row)*step,1.,Color("253a50"))
	for zone in zones.values():
		var hub:=screen(zone.pos)
		for ring in zone.rings:
			var p:=screen(ring.pos)
			var r:float=ring.radius*zoom
			if not canvas.intersects(Rect2(p-Vector2.ONE*r,2.*Vector2.ONE*r)):continue
			draw_circle(p,r,Color(zone.tint,.043))
			draw_arc(p,r*.85,0,TAU,64,Color(zone.tint,.14),1.,true)
			draw_line(hub,p,Color(zone.tint,.25),1.3,true)
			if zoom<.64:continue
			var title:String=ring.group.label
			var pt:=17
			while pt>12 and caption.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>r*1.35:pt-=1
			if caption.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x<=r*1.55:
				_centered(p-Vector2(0,9),title,pt,PAPER,caption)
			_centered(p+Vector2(0,11),str(ring.group.statId).capitalize(),13,zone.tint,caption)
	for link in lines:
		var a:=screen(stars[link[0]].pos)
		var b:=screen(stars[link[1]].pos)
		if not canvas.intersects(Rect2(a,b-a).abs().grow(1.)):continue
		var active:bool=perk_for(link[0]).level>0 and perk_for(link[1]).level>0
		draw_line(a,b,UI.MINT if active else (Color("94b1cf") if selected in link else Color("42617e")),2.5 if active else 1.6,true)
	for id in stars:
		var p:=screen(stars[id].pos)
		if canvas.has_point(p):_draw_star(id,p)
	for zone in zones.values():
		var plate:=_plate(zone)
		if not canvas.intersects(plate):continue
		draw_style_box(UI.box(Color("152c46"),zone.tint,15),plate)
		_centered(plate.get_center(),zone.label,13 if zoom<.5 else 16,zone.tint)
	if hover:
		var perk:=perk_for(hover)
		var label:="%s   ·   %d / %d"%[perk.label,perk.level,perk.get("maxRank",3)]
		var width:=bold.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+28.
		var pt:=screen(stars[hover].pos)
		var anchor_y:float=stars[hover].r*zoom+29.
		var hint:=Vector2(clampf(pt.x,width*.5+5.,size.x-width*.5-5.),pt.y+(-anchor_y if pt.y>anchor_y+20. else anchor_y))
		draw_style_box(UI.box(INK,UI.GOLD,10),Rect2(hint-Vector2(width*.5,17),Vector2(width,34)))
		_centered(hint,label,16,UI.PAPER)

func _draw_star(id:String,pos:Vector2)->void:
	var star:Dictionary=stars[id]
	var perk:=perk_for(id)
	var tier:String=star.tier
	var r:float=star.r*zoom
	var color:Color=star.tint
	var ink:=INK if perk.level>0 else color
	var edge:Color=UI.GOLD if tier=="ornate" else color
	var fill:Color=color if perk.level>0 else INK.lightened(.055)
	if selected==id or hover==id:
		draw_circle(pos,r+7.,Color(UI.GOLD,.22))
		draw_circle(pos,r+5.,UI.GOLD if selected==id else PAPER,false,2.,true)
	if r<6.:
		draw_circle(pos,maxf(2.6,r),edge if perk.level else edge.darkened(.3),true,-1.,true)
		if not perk.level:draw_circle(pos,maxf(1.,r*.59),INK)
		return
	if tier=="ornate" or tier=="large":
		var rays:=12 if tier=="ornate" else 6
		var facets:=PackedVector2Array()
		for i in rays*2:
			facets.append(pos+Vector2.from_angle(PI*i/rays)*(r*1.19 if i%2==0 else r*.92))
		draw_colored_polygon(facets,edge)
	draw_circle(pos,r,fill,true,-1.,true)
	draw_circle(pos,r,edge,false,1.9,true)
	if tier=="ornate":draw_circle(pos,r*.82,ink,false,1.3,true)
	if tier=="active":
		draw_colored_polygon(PackedVector2Array([pos+Vector2(.22,-.72)*r,pos+Vector2(-.49,.1)*r,pos+Vector2(-.09,.1)*r,pos+Vector2(-.19,.63)*r,pos+Vector2(.49,-.12)*r,pos+Vector2(.08,-.12)*r]),ink)
	elif tier=="tiny":
		draw_circle(pos,r*.35,ink,true,-1.,true)
	elif tier=="small":
		draw_colored_polygon(PackedVector2Array([pos+Vector2.UP*r*.61,pos+Vector2.RIGHT*r*.43,pos+Vector2.DOWN*r*.61,pos+Vector2.LEFT*r*.43]),ink)
	else:_centered(pos,star.mark,clampi(roundi(r*1.04),10,28),ink)
	if perk.get("maxRank",3)>1 and r>=10.:
		for i in int(perk.get("maxRank",3)):
			var pip:=pos+Vector2.from_angle(PI*.5+(i-1)*.48)*r
			draw_circle(pip,3.5,INK)
			draw_circle(pip,2.35,UI.GOLD if i<perk.level else Color("6588a7"))
