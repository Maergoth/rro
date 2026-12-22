extends Control
## One job at a time. Slots set the spacing only. Each line and highlighted
## path follows the same prerequisite that the purchase transaction enforces.
const UI=preload("res://scripts/atlas_ui.gd")
const COLORS:=[Color("7cedcc"),Color("ffae84"),Color("92c7ff"),Color("f6d780"),Color("ddadff"),Color("a5df84"),Color("fe9caf")]
const RADII:={"tiny":5.,"small":8.,"large":15.,"ornate":15.,"active":13.,"use":7.,"passive":9.,"practice":5.,"mastery":11.}
const OFFSET:=[Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]
# Each row has a technique, a small step to the next one and a side mastery.
const MAIN:=[
	Vector2(89,42),Vector2(129,39),Vector2(145,19),
	Vector2(169,46),Vector2(207,61),Vector2(216,24),
	Vector2(245,72),Vector2(281,65),Vector2(264,31),
	Vector2(317,47),Vector2(355,39),Vector2(376,19),
	Vector2(388,67),Vector2(397,105),Vector2(360,90),
	Vector2(379,144),Vector2(342,160),Vector2(345,122),
	Vector2(305,148),Vector2(269,126),Vector2(237,104),
	Vector2(230,145),Vector2(204,178),Vector2(212,218)]
const BASIC:=[
	Vector2(89,42),Vector2(135,43),Vector2(154,17),
	Vector2(201,38),Vector2(259,54),Vector2(278,23),
	Vector2(316,68),Vector2(360,103),Vector2(383,68),
	Vector2(329,149),Vector2(271,129),Vector2(249,172)]
const ABILITIES:=[
	Vector2(116,100),Vector2(133,139),Vector2(160,166),
	Vector2(162,90),Vector2(186,118),Vector2(194,143)]
const SHARED:=[Vector2(74,95),Vector2(46,133),Vector2(42,179)]
const PAPER:=Color("ebf5fd")
const INK:=Color("0b1b2d")
const PLATE:=66.
const TOP_ZOOM:=2.8
signal picked(id:String)
signal focused(id:String)
signal zoomed
var zones:Dictionary={}
var stars:Dictionary={}
var lines:Array=[]
var bounds:=Rect2()
var center:=Vector2.ZERO
var zoom:=1.
var min_zoom:=1.
var overall:=0
var role:=""
var selected:=""
var path:Dictionary={}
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
	mouse_exited.connect(_leave)
	visibility_changed.connect(_leave)
	bounds=Rect2(-size*.5,size)
	for key in groups:
		var zone:={"tint":COLORS[zones.size()],"label":titles[key],"branches":[],"ids":[],"lines":[]}
		zones[key]=zone
		for group in groups[key]:
			var side:Vector2=OFFSET[zone.branches.size()]
			var tint:Color=COLORS[zone.branches.size()]
			var main:=BASIC if group.key.ends_with("/fundamentals") else MAIN
			zone.branches.append({"pos":side*Vector2(313,213),"tint":tint,"group":group})
			var ability:=0
			var shared:=0
			for i in group.perks.size():
				var perk:Dictionary=group.perks[i]
				var pos:Vector2
				match perk.tier:
					"active","use":
						pos=ABILITIES[ability]
						ability+=1
					"tiny","small","large","ornate":
						pos=SHARED[shared]
						shared+=1
					_:pos=main[i]
				var radius:float=RADII[perk.tier] if perk.requires else 12.
				stars[perk.id]={"group":group,"index":i,"tier":perk.tier,"r":radius,"pos":pos*side,"tint":tint}
				zone.ids.append(perk.id)
				if perk.requires:zone.lines.append([perk.requires,perk.id])

func pick(id:String)->void:
	selected=id
	path.clear()
	while id:
		path[id]=true
		id=perk_for(id).requires
	queue_redraw()

# Hidden nodes are never hit-tested. Even the smallest steps have an
# enlarged target and are reachable from the text index and arrow keys.
func _hit(at:Vector2)->String:
	var pos:=center+(at-size*.5)/zoom
	var best:=""
	var distance:=INF
	for id in zones[role].ids:
		var star:Dictionary=stars[id]
		var d:float=star.pos.distance_to(pos)
		if d<distance and d<=maxf(star.r+4./zoom,12./zoom):
			best=id
			distance=d
	return best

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
	role=id
	lines=zones[id].lines
	pick("")
	fit()

func focus_skill(id:String)->void:
	if id:_move(stars[id].pos,maxf(zoom,1.65))
	else:fit()

func magnify(factor:float,at:=size*.5)->void:
	var next:=clampf(zoom*factor,min_zoom,TOP_ZOOM)
	_move(center+(at-size*.5)*(1./zoom-1./next),next)

func _leave()->void:
	dragging=false
	_set_hover("")

func _set_hover(id:String)->void:
	if hover==id:return
	hover=id
	mouse_default_cursor_shape=CURSOR_POINTING_HAND if id else CURSOR_ARROW
	queue_redraw()

func _navigate(axis:Vector2)->void:
	var start:Vector2=stars[selected].pos if selected else Vector2.ZERO
	var next:=""
	var best:=INF
	for id in zones[role].ids:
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
					if id:picked.emit(id)
					elif _on_plate(event.position):focused.emit(role)
		else:return
	elif event is InputEventMouseMotion:
		if dragging and (moved or down.distance_to(event.position)>4.):
			moved=true
			_move(anchor+(down-event.position)/zoom,zoom)
		else:_set_hover("plate" if _on_plate(event.position) else _hit(event.position))
	else:return
	accept_event()

func _centered(pos:Vector2,value:String,pt:int,color:Color,face:Font=bold)->void:
	var width:=face.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
	draw_string(face,(pos+Vector2(-.5*width,(face.get_ascent(pt)-face.get_descent(pt))*.5)).round(),value,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,color)

func _draw()->void:
	draw_rect(Rect2(Vector2.ZERO,size),INK)
	if not role:return
	var canvas:=Rect2(Vector2.ZERO,size).grow(70)
	var step:=zoom*35.
	var drift:=screen(Vector2.ZERO).posmod(step)
	for row in ceili(size.y/step):
		for col in ceili(size.x/step):
			draw_circle(drift+Vector2(col,row)*step,1.,Color("1e3346"))
	for section in zones[role].branches:
		var pos:=screen(section.pos)
		var group:Dictionary=section.group
		var learned:=0
		for perk in group.perks:learned+=int(perk.level)
		var label_size:=roundi(17.*zoom)
		while label_size>12 and bold.get_string_size(group.label,HORIZONTAL_ALIGNMENT_LEFT,-1,label_size).x>168.*zoom:
			label_size-=1
		_centered(pos,group.label,label_size,section.tint)
		var sub:="%s   ·   %d / %d"%[str(group.statId).capitalize(),learned,group.perks.size()]
		_centered(pos+Vector2(0,20)*zoom,sub,roundi(13.*zoom),Color("a1bdd2"),caption)
	for link in lines:
		var ends:=link_ends(link)
		if not canvas.intersects(Rect2(ends[0],ends[1]-ends[0]).abs().grow(1.)):continue
		var active:bool=perk_for(link[0]).level and perk_for(link[1]).level
		var lit:bool=link[1] in path
		var color:Color=UI.GOLD if lit else (stars[link[1]].tint if active else Color("415e79"))
		draw_line(ends[0],ends[1],color,zoom*(2.6 if lit or active else 1.65),true)
	for id in zones[role].ids:
		var p:=screen(stars[id].pos)
		if canvas.has_point(p):_draw_star(id,p)
	_draw_plate()
	if hover and hover in stars:_tooltip()

func _draw_plate()->void:
	var p:=screen(Vector2.ZERO)
	var rim:=PLATE*zoom
	draw_circle(p+Vector2(0,3)*zoom,rim,Color("050d1c"),true,-1,true)
	draw_circle(p,rim,UI.GOLD if hover=="plate" else Color("a27545"),true,-1,true)
	draw_circle(p,rim-2.*zoom,Color("ffedc8"),true,-1,true)
	draw_circle(p,rim-6.*zoom,Color("d4b582"),false,1.5*zoom,true)
	draw_circle(p,rim-10.*zoom,Color("efe1c8"),true,-1,true)
	draw_circle(p,rim-14.*zoom,Color("fffbec"),true,-1,true)
	draw_arc(p,rim-5.*zoom,-PI*.5,-PI*.5+TAU*overall/stars.size(),128,Color("008c79"),4.*zoom,true)
	_centered(p+Vector2(0,-26)*zoom,"LEVEL",roundi(13*zoom),Color("426572"))
	_centered(p, str(overall),roundi(32*zoom),INK)
	_centered(p+Vector2(0,26)*zoom,"%d / %d"%[overall,stars.size()],roundi(13*zoom),Color("156c63"))

func _draw_star(id:String,pos:Vector2)->void:
	var star:Dictionary=stars[id]
	var perk:=perk_for(id)
	var r:float=star.r*zoom
	var tint:Color=star.tint
	var edge:Color=tint if perk.level or perk.available else tint.lerp(Color("34465b"),.62)
	var fill:Color=tint if perk.level else INK.lerp(tint,.17 if perk.available else .055)
	var glyph:Color=INK if perk.level else edge
	if id==selected or id==hover:
		draw_circle(pos,r+4.*zoom,UI.GOLD if id==selected else PAPER,false,2.*zoom,true)
	if perk.available:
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
	var value:String=perk.label+"   ·   "+state
	var w:=caption.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+28.
	var point:=screen(star.pos)
	var gap:float=star.r*zoom+10.
	var y:=point.y-gap-36.
	if y<5.:y=point.y+gap
	var rect:=Rect2(clampf(point.x-w*.5,5.,size.x-w-5.),y,w,36.)
	draw_style_box(UI.box(Color("163046"),star.tint,10),rect)
	_centered(rect.get_center(),value,16,PAPER,caption)
