extends RefCounted
## Two vertical intervals per column, below a top surface and above a lamp.
## Only the live room owns the texture. One texel spans 12.5 cm, so a 36 m
## by 24 m restaurant needs 432 KiB regardless of how many seats are filled.
const GRID:=8
const STEP:=GRID >> 1
const RANGE:=4.
var layout:Dictionary={}
var texture:ImageTexture
var base:Image
var frame:Image
var bounds:Rect2i
var last_stamp:=-1
var lamp_gain:=-1.
var built:=-1

func disable() -> void:
	if not texture:return
	if Engine.get_meta("rro_trace_owner",0)==get_instance_id():
		RenderingServer.global_shader_parameter_set("rro_trace_light",Vector2.ZERO)
		RenderingServer.global_shader_parameter_set("rro_trace_room",null)
		Engine.remove_meta("rro_trace_owner")
	texture=null
	base=null
	frame=null
	built=-1
	last_stamp=-1

func enable(view,enabled:bool) -> void:
	if not enabled or not layout or not layout.width or not layout.height:
		disable()
		return
	if built!=view.map_hash:
		disable()
		built=view.map_hash
		bounds=Rect2i(0,0,int(layout.width)*STEP,int(layout.height)*STEP)
		base=Image.create_empty(bounds.size.x,bounds.size.y*2,false,Image.FORMAT_RGBA8)
		for obj in view.placed.values():
			var item:Dictionary=view.library.index[obj.get_meta("model_key")]
			var lift:=float(obj.get_meta("base_height",0.))
			if obj.position.y-lift>.2 or float(item.min[2])>.5:continue
			var width:=float(item.max[0])-float(item.min[0])
			var depth:=float(item.max[1])-float(item.min[1])
			var span:Vector3=obj.basis.x.abs()*width+obj.basis.z.abs()*depth
			var size:=Vector2(span.x,span.z)
			var center:=Vector2(obj.position.x,obj.position.z)
			var color:=Color(.27,.31,.34) if not item.get("seats",[]) else Color(.31,.14,.06)
			color.a=minf(1.,(float(item.max[2])+lift)/RANGE)
			var box:=Rect2i(((center-size*.5)*GRID).round(),(size*GRID).round())
			base.fill_rect(box.intersection(bounds),color)
		for edge in layout.walls:
			if edge.openingType in view.OPENINGS:continue
			var point:=Vector2i(edge.x,edge.y)*STEP
			if edge.edge=="east":point.x+=STEP-1
			if edge.edge=="south":point.y+=STEP-1
			var size:=Vector2i(1,STEP) if edge.edge in ["east","west"] else Vector2i(STEP,1)
			var panel:=Color(.31,.16,.08) if edge.wallStyleId=="oak-panel" else Color(.53,.51,.47)
			panel=preload("res://scripts/finishes.gd").tint(edge.wallStyleId,panel)
			if edge.openingType=="window":panel=Color(.45,.67,.78)
			panel.a=view.WALL_HEIGHT/RANGE
			base.fill_rect(Rect2i(point,size).intersection(bounds),panel)
		lamp_gain=-1.
		frame=Image.new()
		frame.copy_from(base)
		texture=ImageTexture.create_from_image(frame)
	Engine.set_meta("rro_trace_owner",get_instance_id())
	RenderingServer.global_shader_parameter_set("rro_trace_room",texture)
	update(view,0.)

func update(view,_delta:float) -> void:
	# Bake each fixture's gain only when the switch moves. The first lamp
	# can be over kitchen flooring even when the rest of the room is dim.
	if lamp_gain!=view.house_gain:
		lamp_gain=view.house_gain
		for lamp in view.overhead:
			var p:=Vector2i(Vector2(lamp.position.x,lamp.position.z)*GRID)
			var box:=Rect2i(p-Vector2i.ONE,Vector2i(3,3)).intersection(bounds)
			box.position.y+=bounds.size.y
			var bulb:Color=lamp.light_color.srgb_to_linear()*(lamp.light_energy/float(lamp.get_meta("base_energy")))
			bulb.a=lamp.position.y/RANGE
			base.fill_rect(box,bulb)
	var lit:=1. if view.overhead and view.overhead[0].visible else 0.
	var fill:float=view.lens.environment.ambient_light_energy
	RenderingServer.global_shader_parameter_set("rro_trace_light",Vector2(fill,lit))
	# Only people close enough for a ray to hit need a silhouette. Avoid
	# texture uploads when the nearby floor hasn't changed.
	var near:=PackedVector3Array()
	var eye:Vector3=view.lens.global_position
	for people:Dictionary in [view.actors,view.coworkers.crew,view.diners.guests]:
		for key in people:
			var person:Dictionary=people[key]
			var p:Vector3=person.actor.global_position
			if eye.distance_squared_to(p)>100.:continue
			var sitting:bool=person.has("seat") or person.get("sit",0.)>.5
			near.append(Vector3(floorf(p.x*GRID),1.21 if sitting else 1.67,floorf(p.z*GRID)))
	var stamp:=hash([near,lamp_gain])
	if stamp==last_stamp:return
	last_stamp=stamp
	frame.copy_from(base)
	for p in near:
		var box:=Rect2i(int(p.x)-1,int(p.z)-1,3,3)
		frame.fill_rect(box.intersection(bounds),Color(.065,.074,.089,p.y/RANGE))
	texture.update(frame)
