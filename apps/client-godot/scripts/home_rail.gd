extends "res://scripts/service_props.gd"
## Fixed-pose copies of the tailored garment surfaces. The rail needs no
## skeletons or animation updates. A shared hook moves forward for inspection.
const BRASS:="e8af58"
const OAK:="a65532"
const INK:="12303a"
const CREAM:="fff4cf"
var row:Node3D
var view
var hangers:Array[Node3D]=[]
var garment:={}
var track:Node3D
var upper:Label3D
var lower:Label3D
var deck:Array=[]
var selected:Node3D
var glide:Tween
var catalog:={}
var palette:={}
var queue:Array=[]

func build(room,parent:Node3D) -> void:
	view=room
	row=parent
	_start()
	# Bent brass crook and hardwood shoulder bar.
	_part("rim",Vector3(0,-.009,0),Vector3(.026,.049,.026),BRASS,Vector3(PI*.5,0,0))
	_part("disk",Vector3(0,-.054,0),Vector3(.004,.025,.004),BRASS)
	for s in [-1.,1.]:
		_part("box",Vector3(s*.078,-.096,0),Vector3(.087,.009,.013),OAK,Vector3(0,0,-s*.29))
		_part("button",Vector3(s*.155,-.119,0),Vector3(.009,.013,.009),OAK,Vector3(PI*.5,0,0))
	_part("disk",Vector3(0,-.117,0),Vector3(.004,.153,.004),BRASS,Vector3(0,0,PI*.5))
	var hanger:=_textured("hook","timber")
	_start()
	_part("box",Vector3(0,.067,-.219),Vector3(.017,.01,.243),BRASS)
	_part("disk",Vector3(0,.036,0),Vector3(.008,.036,.008),BRASS)
	_part("disk",Vector3(0,0,0),Vector3(.01,.018,.01),BRASS,Vector3(PI*.5,0,0))
	track=add_mesh(parent,_textured("track","steel"))
	track.position=Vector3(0,1.43,.457)
	track.visible=false
	upper=label(.239,CREAM)
	lower=label(.186,"75e8d7")
	for i in 6:
		var hook:=add_mesh(parent,hanger)
		hook.position=rail_point(i)
		hook.rotation.y=PI*.5
		hangers.append(hook)
	upper.text="Six hangers"
	lower.text=parent.get_parent().get_meta("cabinet_name","Oak wardrobe")
	var lamp:=OmniLight3D.new()
	lamp.position=Vector3(0,1.41,.74)
	lamp.light_color=Color("ffdfb6")
	lamp.omni_range=1.45
	lamp.light_energy=.47
	lamp.omni_attenuation=.37
	parent.add_child(lamp)

func rail_point(i:int) -> Vector3:
	return Vector3((i-2.5)*.115,1.43,0.)

func add_mesh(parent:Node3D,mesh:Mesh) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	parent.add_child(node)
	return node

func label(height:float,color:String) -> Label3D:
	var tag:=Label3D.new()
	tag.position=Vector3(0,height,.217)
	tag.modulate=Color(color)
	tag.font=preload("res://scripts/atlas_ui.gd").font(700)
	tag.pixel_size=.00054
	tag.font_size=48
	tag.outline_size=0
	row.add_child(tag)
	return tag

# Each outfit panel has the same rest-space origin. Normalise the combined
# bounds once so jackets, clipped trousers and shoe pairs each sit naturally.
func cut(item:Dictionary) -> Node3D:
	var parts_list:Array
	var index:=int(item.value)
	match item.field:
		"top":
			var top:String=view.wardrobe.CASUAL_TOPS[index]
			parts_list=[top,top+"_front"]
		"legs":
			var leg:String=view.wardrobe.BOTTOMS[index]
			parts_list=[leg,leg+"_upper",leg+"_belt"]
		"shoes":parts_list=[view.wardrobe.SHOES[index]]
	var group:=Node3D.new()
	var bounds:=AABB()
	for id in parts_list:
		var source:Node3D=view.renderer.load_art(view.wardrobe.PATH%id,0)
		for mesh in source.find_children("*","MeshInstance3D",true,false):
			var part:=add_mesh(group,mesh.mesh)
			for j in mesh.mesh.get_surface_count():
				var mat:StandardMaterial3D=mesh.mesh.surface_get_material(j)
				var paint:ShaderMaterial=mesh.get_surface_override_material(j)
				paint.set_shader_parameter("pigment",view.appearance.garment_color(id,mat.resource_name,mat.albedo_color,palette,""))
				part.set_surface_override_material(j,paint)
			bounds=bounds.merge(part.get_aabb()) if bounds.has_volume() else part.get_aabb()
		source.free()
	view.renderer.contours.clear()
	var height:=.477 if item.field=="top" else .768 if item.field=="legs" else .207
	var pivot:=Node3D.new()
	pivot.add_child(group)
	group.scale=Vector3(.355,height,.157)/bounds.size.max(Vector3.ONE*.001)
	group.position=Vector3(0,-.077 if item.field=="top" else -.112,0)-group.scale*(bounds.get_center()+Vector3.UP*bounds.size.y*.5)
	if item.field=="shoes":
		group.position.y-=.012
		_start()
		for s in [-1.,1.]:
			_part("box",Vector3(.093*s,-.198,-.081),Vector3(.009,.093,.004),BRASS)
			_part("box",Vector3(.093*s,-.327,0),Vector3(.081,.004,.088),OAK)
			_part("box",Vector3(.093*s,-.31,.084),Vector3(.081,.014,.004),BRASS)
		add_mesh(pivot,_textured("shoe-bar","steel"))
	if item.field=="legs":
		_start()
		for s in [-1.,1.]:_part("box",Vector3(.111*s,-.127,.078),Vector3(.018,.031,.009),BRASS)
		add_mesh(pivot,_textured("clips","steel"))
	return pivot

func set_contents(slots:Array,items:Dictionary,look:Dictionary) -> void:
	catalog=items
	var previous:=palette
	palette=view.appearance.palette(view.appearance.account(look))
	queue.clear()
	settle()
	# A sale or transfer affects at most one hanger. Keep the other fitted
	# garments and only load replacements on the following idle frames.
	for key in garment.keys():
		if previous==palette and deck.find(key)==slots.find(key):continue
		retire(garment[key])
		garment.erase(key)
	deck=slots.duplicate()
	for i in deck.size():
		if deck[i] and catalog.has(deck[i]) and not garment.has(deck[i]):queue.append(i)

func fit(i:int) -> void:
	var key:String=deck[i]
	if garment.has(key):return
	var piece:Node3D=cut(catalog[key])
	hangers[i].add_child(piece)
	piece.scale.z=.5
	garment[key]=piece

func next_load() -> void:
	if not queue.is_empty():fit(queue.pop_front())

# Remove the piece before fitting a replacement on this hook. Defer freeing
# its shader materials until the renderer has processed the last pose.
func retire(piece:Node3D) -> void:
	piece.get_parent().remove_child(piece)
	piece.queue_free()

func settle() -> void:
	if glide:glide.kill()
	for i in hangers.size():
		hangers[i].position=rail_point(i)
		hangers[i].rotation.y=PI*.5
		if i<deck.size() and garment.has(deck[i]):garment[deck[i]].scale=Vector3(1.,1.,.5)
	if is_instance_valid(selected) and selected not in hangers:retire(selected)
	selected=null
	track.visible=false

func show_piece(key:String,label_text:String,detail:String,direction:int) -> void:
	settle()
	upper.text=label_text
	lower.text=detail
	for tag in [upper,lower]:
		var length:float=tag.font.get_string_size(tag.text,HORIZONTAL_ALIGNMENT_LEFT,-1,tag.font_size).x
		tag.pixel_size=minf(.00086,.578/maxf(1.,length))
	if not key:return
	var slot:=deck.find(key)
	if slot>=0:
		fit(slot)
		selected=hangers[slot]
	else:
		selected=add_mesh(row,meshes.hook)
		selected.position=Vector3(direction*.26,1.43,.31)
		selected.rotation.y=direction*.8
		selected.add_child(cut(catalog[key]))
	track.visible=true
	glide=row.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	glide.tween_property(selected,"position",track.position,.21)
	var kind:String=catalog[key].field
	glide.tween_property(selected,"rotation:y",(-.52 if kind=="shoes" else -.106)*direction,.24)
	var piece:Node3D=selected.get_child(0)
	var size:=Vector3(1.47,.92,1.) if kind=="top" else Vector3(1.,1.,1.63) if kind=="shoes" else Vector3.ONE
	glide.tween_property(piece,"scale",size,.21)
