extends Control
## All professions share one coordinate system. A job shortcut moves the
## camera. Only prerequisites from the server can draw a connecting line.
const UI=preload("res://scripts/atlas_ui.gd")
const COLORS:=[Color("78dfc1"),Color("ffab73"),Color("88c7ff"),Color("f8d276"),Color("d1a1fc"),Color("abdc7b"),Color("ff93ae")]
const RADII:={"tiny":6.,"small":9.,"large":15.,"ornate":16.,"active":12.,"use":7.,"passive":10.,"practice":5.,"mastery":11.}
const PAPER:=Color("edf6ff")
const INK:=Color("091828")
const PLATE:=211.
const ROOT:=424.
const RIM:=1060.
const TOP_ZOOM:=2.8
signal picked(id:String)
signal focused(id:String)
signal zoomed
var zones:Dictionary={}
var stars:Dictionary={}
var lines:Array=[]
var center:=Vector2.ZERO
var zoom:=1.
var min_zoom:=1.
var overall:=0
var role:=""
var selected:=""
var path:Dictionary={}
var hover:=""
var hot_job:=""
var dragging:=false
var moved:=false
var down:Vector2
var anchor:Vector2
var bold:=UI.font(770)
var caption:=UI.font(640)
var display:=UI.font(830,true)
var matches:Dictionary={}
var filtering:=false
var job_boxes:Dictionary={}
var labels:Array[Rect2]=[]

func setup(groups:Dictionary,titles:Dictionary)->void:
	clip_contents=true
	focus_mode=FOCUS_ALL
	mouse_exited.connect(_leave)
	visibility_changed.connect(_leave)
	var slice:=TAU/groups.size()
	min_zoom=minf((size.y-110.)/(RIM*2.),(size.x-292.)/(RIM*2.))
	for key in groups:
		var angle:float=-PI*.5+slice*zones.size()
		var tint:Color=COLORS[zones.size()%COLORS.size()]
		var zone:={"tint":tint,"label":titles[key],"branches":[],"ids":[],"lines":[],
			"axis":Vector2.from_angle(angle),"angle":angle,"span":slice*.5-.018,
			"area":Rect2(Vector2.from_angle(angle)*ROOT,Vector2.ZERO),"learned":0}
		zones[key]=zone
		var step:float=(slice-.04)/groups[key].size()
		for group in groups[key]:
			var slot:int=zone.branches.size()
			var theta:float=angle+step*(slot-(groups[key].size()-1)*.5)
			var axis:=Vector2.from_angle(theta)
			var pos:=axis*(RIM+46.)
			var ink:=tint.lerp(PAPER,.055*slot)
			zone.branches.append({"pos":pos,"tint":ink,"group":group,"angle":theta,"learned":0})
			zone.area=zone.area.expand(pos)
			# The core technique runs outward. Alternate the optional mastery
			# spurs, leaving the inside of the fan for abilities and attributes.
			var count:=0
			for perk in group.perks:
				if perk.tier=="passive":count+=1
			var ability:=0
			var shared:=0
			for i in group.perks.size():
				var perk:Dictionary=group.perks[i]
				var point:Vector2
				match perk.tier:
					"active","use":
						var step_in:=ability%3
						var side:=1. if ability<3 else -1.
						point=Vector2(375.-step_in*39.,side*(37.-step_in*4.))
						ability+=1
					"tiny","small","large","ornate":
						point=Vector2(366.-shared*55.,0)
						shared+=1
					_:
						var index:=floori(i/3.)
						var practice:bool=i%3!=0
						var sign_x:=1. if (index+slot)%2 else -1.
						var d:=(index*2+int(practice))/float(count*2-1)
						var radial:=lerpf(ROOT,RIM-56.,d)
						var side:=sign_x*(8.+d*8.) if practice else 0.
						if i%3==2:
							side+=sign_x*(24.+d*24.)
							radial+=10.
						point=Vector2(radial,side)
				point=point.rotated(theta)
				var radius:float=RADII[perk.tier] if perk.requires else 14.
				stars[perk.id]={"group":group,"index":i,"tier":perk.tier,"r":radius,"pos":point,"tint":ink}
				zone.ids.append(perk.id)
				zone.area=zone.area.expand(point)
				if perk.requires:
					var pair:=[perk.requires,perk.id]
					zone.lines.append(pair)
					lines.append(pair)
	fit()

func update_counts()->void:
	for zone in zones.values():
		zone.learned=0
		for branch in zone.branches:
			branch.learned=0
			for perk in branch.group.perks:branch.learned+=int(perk.level)
			zone.learned+=branch.learned
	queue_redraw()

func pick(id:String)->void:
	selected=id
	path.clear()
	while id:
		path[id]=true
		id=perk_for(id).requires
	queue_redraw()

func _hit(at:Vector2)->String:
	var pos:=center+(at-size*.5)/zoom
	var best:=""
	var distance:=INF
	for zone in zones.values():
		if not zone.area.grow(16.+12./zoom).has_point(pos):continue
		for id in zone.ids:
			var star:Dictionary=stars[id]
			var d:float=star.pos.distance_squared_to(pos)
			var limit:=maxf(star.r+4./zoom,11./zoom)
			if d<distance and d<=limit*limit:
				best=id
				distance=d
	return best

func _job_at(at:Vector2)->String:
	for key in job_boxes:
		if job_boxes[key].has_point(at):return key
	return ""

func _on_plate(at:Vector2)->bool:
	return at.distance_to(screen(Vector2.ZERO))<=PLATE*zoom

func link_ends(pair:Array)->PackedVector2Array:
	var a:Dictionary=stars[pair[0]]
	var b:Dictionary=stars[pair[1]]
	var ray:Vector2=a.pos.direction_to(b.pos)
	var r1:float=a.r+(5. if pair[0]==selected or pair[0]==hover else 1.)
	var r2:float=b.r+(5. if pair[1]==selected or pair[1]==hover else 1.)
	return PackedVector2Array([screen(a.pos+ray*r1),screen(b.pos-ray*r2)])

func perk_for(id:String)->Dictionary:
	var star:Dictionary=stars[id]
	return star.group.perks[star.index]

func screen(point:Vector2)->Vector2:
	return size*.5+(point-center)*zoom

func _move(target:Vector2,scale_to:float)->void:
	zoom=clampf(scale_to,min_zoom,TOP_ZOOM)
	center=target.limit_length(RIM+20.) if zoom>min_zoom else Vector2.ZERO
	_set_hover("")
	_layout_jobs()
	zoomed.emit()
	queue_redraw()

func fit()->void:
	_move(Vector2.ZERO,min_zoom)

func focus_role(id:String)->void:
	role=id
	pick("")
	var box:Rect2=zones[id].area.grow(63.)
	_move(box.get_center(),minf(size.x/box.size.x,size.y/box.size.y))

func focus_skill(id:String)->void:
	if id:_move(stars[id].pos,maxf(zoom,1.52))
	else:fit()

func magnify(factor:float,at:=size*.5)->void:
	var next:=clampf(zoom*factor,min_zoom,TOP_ZOOM)
	_move(center+(at-size*.5)*(1./zoom-1./next),next)

func _leave()->void:
	dragging=false
	_set_hover("")

func _set_hover(id:String,job:="")->void:
	if hover==id and hot_job==job:return
	hover=id
	hot_job=job
	mouse_default_cursor_shape=CURSOR_POINTING_HAND if id or job else CURSOR_ARROW
	queue_redraw()

func _navigate(axis:Vector2)->void:
	var start:Vector2=stars[selected].pos if selected else center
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
					var job:=_job_at(event.position)
					if job:focused.emit(job)
					elif _on_plate(event.position):focused.emit("")
					else:
						var id:=_hit(event.position)
						if id:
							picked.emit(id)
							if zoom<.38 or event.double_click:focus_skill(id)
		else:return
	elif event is InputEventMouseMotion:
		if dragging and (moved or down.distance_to(event.position)>4.):
			moved=true
			_move(anchor+(down-event.position)/zoom,zoom)
		else:
			var job:=_job_at(event.position)
			_set_hover("" if job else ("plate" if _on_plate(event.position) else _hit(event.position)),job)
	else:return
	accept_event()

func _centered(pos:Vector2,value:String,pt:int,color:Color,face:Font=bold)->void:
	var width:=face.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
	draw_string(face,(pos+Vector2(-.5*width,(face.get_ascent(pt)-face.get_descent(pt))*.5)).round(),value,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,color)

func _layout_jobs()->void:
	job_boxes.clear()
	var canvas:=Rect2(Vector2.ZERO,size)
	for key in zones:
		var zone:Dictionary=zones[key]
		var normal:Vector2=zone.axis
		var w:=maxf(99.,bold.get_string_size(zone.label,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+27.)
		var offset:=Vector2(normal.x*(w*.5+13.),normal.y*30.)
		var p:=screen(normal*(RIM+16.))+offset
		var rect:=Rect2((p-Vector2(w*.5,19)).round(),Vector2(w,38))
		if canvas.encloses(rect):job_boxes[key]=rect

func _draw()->void:
	draw_rect(Rect2(Vector2.ZERO,size),INK)
	if not role:return
	labels.clear()
	var canvas:=Rect2(Vector2.ZERO,size).grow(54.)
	var region:=Rect2(center-size*.5/zoom,size/zoom).grow(64.)
	var step:=clampf(zoom*92.,24.,56.)
	var drift:=screen(Vector2.ZERO).posmod(step)
	for row in ceili(size.y/step):
		for col in ceili(size.x/step):
			draw_circle(drift+Vector2(col,row)*step,1.,Color("183048"))
	# Broad coloured territories and the engraved rim identify the jobs.
	# Each spoke keeps its own unconnected starting skill.
	var p:=screen(Vector2.ZERO)
	var scale_factor:=maxf(zoom,.55)
	for key in zones:
		var zone:Dictionary=zones[key]
		if not zone.area.grow(220.).intersects(region):continue
		var angle:float=zone.angle
		var span:float=zone.span
		var tint:Color=zone.tint
		var lit:bool=key==role or key==hot_job
		var inner:=(PLATE+17.)*zoom
		var outer:=RIM*zoom
		draw_arc(p,(inner+outer)*.5,angle-span,angle+span,48,Color(tint,.115 if lit else .052),outer-inner,true)
		draw_arc(p,outer,angle-span,angle+span,48,Color(tint,.94 if lit else .5),2. if lit else 1.,true)
		draw_arc(p,inner,angle-span,angle+span,24,Color(tint,.52),1.,true)
		for i in 33:
			var normal:=Vector2.from_angle(angle+span*(i/16.-1.))
			var length:float=9. if i%8==0 else 5. if i%2==0 else 2.
			draw_line(p+normal*(outer-length),p+normal*outer,Color(tint,.57 if i%8==0 else .25),1.,true)
		for link in zone.lines:
			var ends:=link_ends(link)
			if not canvas.intersects(Rect2(ends[0],ends[1]-ends[0]).abs().grow(1.)):continue
			var active:bool=perk_for(link[0]).level and perk_for(link[1]).level
			var traced:bool=link[1] in path
			var color:Color=UI.GOLD if traced else (tint if active else tint.lerp(Color("293d51"),.66))
			if filtering and link[1] not in matches:color.a=.28
			draw_line(ends[0],ends[1],color,scale_factor*(2.9 if traced or active else 1.65),true)
		for id in zone.ids:
			var at:=screen(stars[id].pos)
			if canvas.has_point(at):_draw_star(id,at)
	_draw_plate()
	_draw_jobs()
	if zoom>.39:_draw_branches()
	if zoom>=.94:_skill_names(region)
	if hover and hover in stars:_tooltip()

func _draw_plate()->void:
	var p:=screen(Vector2.ZERO)
	var rim:=PLATE*zoom
	if not Rect2(Vector2.ZERO,size).grow(rim).has_point(p):return
	var ivory:=Color("fff0c9")
	draw_circle(p,rim,UI.GOLD if hover=="plate" else Color("c19b62"),true,-1,true)
	draw_circle(p,rim*.968,Color("142a3f"),true,-1,true)
	draw_circle(p,rim*.84,Color("071625"),true,-1,true)
	draw_circle(p,rim*.84,Color("967848"),false,maxf(1.,rim*.008),true)
	if overall:
		draw_arc(p,rim*.903,-PI*.5,-PI*.5+TAU*overall/stars.size(),144,UI.MINT,maxf(2.,rim*.066),true)
	var small:=clampi(roundi(rim*.17),10,19)
	var big:=clampi(roundi(rim*.5),22,63)
	var amount:="%d / %d"%[overall,stars.size()]
	var dy:=minf(rim*.424,57.)
	_centered(p-Vector2(0,dy),"LEVEL",small,UI.GOLD)
	_centered(p,str(overall),big,ivory,display)
	_centered(p+Vector2(0,dy),amount,small,UI.MINT,caption)

func _draw_jobs()->void:
	for key in job_boxes:
		var rect:Rect2=job_boxes[key]
		var zone:Dictionary=zones[key]
		var tint:Color=zone.tint
		var lit:bool=key==hot_job or key==role
		draw_style_box(UI.box(INK.lerp(tint,.22 if lit else .095),Color(tint,1. if lit else .5),11),rect)
		var p:=rect.get_center()
		_centered(p-Vector2(0,7),zone.label,16,tint)
		_centered(p+Vector2(0,9),"%d / %d"%[zone.learned,zone.ids.size()],12,PAPER,caption)
		labels.append(rect)

func _can_label(box:Rect2)->bool:
	if not Rect2(Vector2.ZERO,size).encloses(box):return false
	for used in labels:
		if box.intersects(used):return false
	return true

func _draw_branches()->void:
	for zone in zones.values():
		for branch in zone.branches:
			var p:=screen(branch.pos)
			var title:String=branch.group.label
			var pt:=clampi(roundi(zoom*22.),12,18)
			var w:=bold.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x+10.
			while w>220.*zoom and pt>11:
				pt-=1
				w=bold.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x+10.
			var box:=Rect2(p-Vector2(w*.5,pt*.8),Vector2(w,pt*1.6))
			if not _can_label(box):continue
			_centered(p,title,pt,branch.tint)
			labels.append(box)
			if zoom>=.8:
				var sub:="%d / %d"%[branch.learned,branch.group.perks.size()]
				var next:=Rect2(box.position+Vector2(0,pt+2.),box.size)
				if _can_label(next):
					_centered(next.get_center(),sub,13,UI.DIM,caption)
					labels.append(next)

# Name techniques as space permits. Keep targets clear, including the small
# practice nodes. Focused and available names get the first choice of space.
func _skill_names(region:Rect2)->void:
	var candidates:=[[],[],[]]
	for zone in zones.values():
		if not zone.area.intersects(region):continue
		for id in zone.ids:
			var star:Dictionary=stars[id]
			if not region.has_point(star.pos):continue
			var half:Vector2=Vector2.ONE*(star.r*zoom+4.)
			labels.append(Rect2(screen(star.pos)-half,half*2.))
			if id==hover or (filtering and not matches.has(id)):continue
			var perk:=perk_for(id)
			if id==selected or filtering:candidates[0].append(id)
			elif (perk.level or perk.available) and star.tier!="practice":candidates[1].append(id)
			elif star.tier in ["active","passive","large","ornate"] or zoom>2.:candidates[2].append(id)
	for priority in candidates:
		for id in priority:
			var star:Dictionary=stars[id]
			var title:String=perk_for(id).label
			var p:=screen(star.pos)
			var pt:=15 if id==selected else 13
			var w:=caption.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x+12.
			var dim:=Vector2(w,pt+7.)
			for axis in [Vector2.RIGHT,Vector2.LEFT,Vector2.DOWN,Vector2.UP]:
				var q:Vector2=p+axis*(dim*.5+Vector2.ONE*(star.r*zoom+6.))
				var box:=Rect2(q-dim*.5,dim)
				if not _can_label(box) or screen(Vector2.ZERO).distance_to(screen(Vector2.ZERO).clamp(box.position,box.end))<PLATE*zoom+3.:continue
				draw_style_box(UI.box(Color("091828e6"),Color.TRANSPARENT,5),box)
				_centered(q,title,pt,UI.GOLD if id==selected else PAPER,caption)
				labels.append(box.grow(1.))
				break

func _draw_star(id:String,pos:Vector2)->void:
	var star:Dictionary=stars[id]
	var perk:=perk_for(id)
	var r:float=star.r*zoom
	var tint:Color=star.tint
	var edge:Color=tint if perk.level or perk.available else tint.lerp(Color("34465b"),.62)
	var fill:Color=tint if perk.level else INK.lerp(tint,.17 if perk.available else .055)
	var match_found:bool=id in matches
	if filtering and not match_found and id!=hover:
		edge=edge.lerp(INK,.78)
		fill=fill.lerp(INK,.8)
	var glyph:Color=INK if perk.level else edge
	if zoom<.48:
		if (perk.available and not filtering) or match_found or id==selected:
			draw_circle(pos,r+2.8,Color(UI.GOLD if id==selected or match_found else tint,.35),true,-1,true)
		if id==hover or id==selected:
			draw_circle(pos,r+1.,PAPER,false,1.,true)
		draw_circle(pos,r,UI.GOLD if match_found else edge,true,-1,true)
		if not perk.level and not match_found and r>=2.:
			draw_circle(pos,r*.55,INK,true,-1,true)
		return
	if match_found:draw_circle(pos,r+3.*zoom,UI.GOLD,false,2.*zoom,true)
	if id==selected or id==hover:
		draw_circle(pos,r+4.*zoom,UI.GOLD if id==selected else PAPER,false,2.*zoom,true)
	if perk.available and (not filtering or match_found):
		draw_circle(pos,r+2.*zoom,Color(tint,.17),true,-1,true)
	draw_circle(pos,r,fill,true,-1,true)
	draw_circle(pos,r,edge,false,1.85*zoom,true)
	if not perk.requires or star.tier in ["large","ornate"]:
		draw_circle(pos,r-3.25*zoom,glyph,false,zoom,true)
	match star.tier:
		"active":
			var bolt:=PackedVector2Array()
			for v in [Vector2(.2,-.65),Vector2(-.46,.1),Vector2(-.08,.1),Vector2(-.2,.65),Vector2(.46,-.1),Vector2(.08,-.1)]:
				bolt.append(pos+v*r)
			draw_colored_polygon(bolt,glyph)
		"use":
			for axis in [Vector2.RIGHT,Vector2.UP]:
				draw_line(pos-axis*r*.5,pos+axis*r*.5,glyph,1.5*zoom,true)
		"mastery","large","ornate":
			var spikes:=8 if star.tier=="ornate" else 4
			var points:=PackedVector2Array()
			for i in spikes*2:
				points.append(pos+Vector2.RIGHT.rotated(i*PI/spikes)*r*(.28 if i%2 else .62))
			draw_colored_polygon(points,glyph)
		_:
			if star.tier not in ["tiny","practice"]:
				draw_circle(pos,r*.31,glyph,true,-1,true)

func _tooltip()->void:
	var star:Dictionary=stars[hover]
	var perk:=perk_for(hover)
	var state:="Learned" if perk.level else ("Available" if perk.available else "Locked")
	var value:String=zones[star.group.role].label+"   ·   "+perk.label+"   ·   "+state
	var w:=caption.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+28.
	var point:=screen(star.pos)
	var gap:float=star.r*zoom+10.
	var y:=point.y-gap-36.
	if y<5.:y=point.y+gap
	var rect:=Rect2(clampf(point.x-w*.5,5.,size.x-w-5.),y,w,36.)
	draw_style_box(UI.box(Color("163046"),star.tint,10),rect)
	_centered(rect.get_center(),value,16,PAPER,caption)
