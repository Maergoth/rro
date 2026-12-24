extends Node3D
## Seat-local props follow the public course and visible tickets. Reorders,
## sensing rolls and the customer's private choices never enter this layer.
const UI=preload("res://scripts/atlas_ui.gd")
static var meshes:Dictionary={}
var mode:=""
var book:MeshInstance3D
var left:MeshInstance3D
var right:MeshInstance3D
var detailed_only:=false
var _distant:=false
var _last_lift:=-1.
var _last_opening:=-1.
var _last_paid:=-1.
var presenter:Node3D
var flap:Node3D
var card:MeshInstance3D
var lift:=0.
var seated:=0.
var phase_age:=0.
var reach:=.425
var variation:=0.
var lays_flat:=false
var ready_to_order:=false

# Build each piece once. Paper edges, print, stitching and metal trim share
# a single vertex-coloured mesh per moving part, even on a sixteen-top.
static func _box(st:SurfaceTool,c:Color,p:Vector3,s:Vector3) -> void:
	var box:=BoxMesh.new()
	box.size=s
	var arrays:=box.get_mesh_arrays()
	for index in arrays[Mesh.ARRAY_INDEX]:
		st.set_color(c)
		st.set_normal(arrays[Mesh.ARRAY_NORMAL][index])
		st.add_vertex(p+arrays[Mesh.ARRAY_VERTEX][index])

# Print MENU with 14 flat strokes in the cover surface. The lettering is
# only a few pixels tall at this distance. Nearby books keep the font.
static func _title(st:SurfaceTool) -> void:
	var strokes:=[
		[Vector2(32,-10),Vector2(32,10),Vector2(41,0),Vector2(50,10),Vector2(50,-10)],
		[Vector2(72,10),Vector2(58,10),Vector2(58,-10),Vector2(72,-10)],
		[Vector2(58,0),Vector2(69,0)],
		[Vector2(80,-10),Vector2(80,10),Vector2(96,-10),Vector2(96,10)],
		[Vector2(104,10),Vector2(104,-10),Vector2(120,-10),Vector2(120,10)]]
	for line in strokes:
		for i in range(1,line.size()):
			var along:Vector2=(line[i]-line[i-1]).normalized()*1.6
			var across:=along.orthogonal()
			var a:Vector2=line[i-1]-along
			var b:Vector2=line[i]+along
			for p in [a+across,a-across,b-across,a+across,b-across,b+across]:
				st.set_color(Color("ffdf9a"))
				st.set_normal(Vector3.DOWN)
				st.add_vertex(Vector3(p.x,-7.,p.y)*.001)

static func _make_mesh(key:String) -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cover:=Color("145451")
	var gilt:=Color("ffca6f")
	var paper:=Color("fff0cb")
	var ink:=Color("55362b")
	var leather:=Color("392630")
	match key:
		"menu","inside","far_menu","far_inside":
			_box(st,cover,Vector3(.076,0,0),Vector3(.152,.009,.242))
			_box(st,gilt,Vector3(.076,-.005,0),Vector3(.135,.001,.225))
			_box(st,cover,Vector3(.076,-.006,0),Vector3(.129,.001,.219))
			for z in [-.035,.035]:
				_box(st,gilt,Vector3(.076,-.007,z),Vector3(.08,.001,.002))
			_box(st,paper,Vector3(.075,.005,0),Vector3(.144,.004,.231))
			var up:=1. if key.ends_with("menu") else -1.
			var simple:=key.begins_with("far_")
			if key=="far_menu":_title(st)
			for j in 3:
				var z:=(.092-j*.069)*up
				_box(st,Color("ab442d"),Vector3(.077,.0075,z),Vector3(.082,.001,.008))
				for i in (1 if simple else 4):
					var line:=z-(.015+i*.011)*up
					_box(st,ink,Vector3(.076+.010*up,.0075,line),Vector3(.078-.008*(i%3),.001,.0033))
					if not simple:_box(st,ink,Vector3(.076-.048*up,.0075,line),Vector3(.019,.001,.0033))
		"spine":
			_box(st,Color("0a3533"),Vector3.ZERO,Vector3(.012,.012,.243))
			for z in [-.10,-.087,.087,.10]:
				_box(st,gilt,Vector3(0,0,z),Vector3(.013,.013,.005))
		"bill","flap":
			_box(st,leather,Vector3(0,0,.091),Vector3(.107,.009,.182))
			var front:=1. if key=="flap" else -1.
			_box(st,gilt,Vector3(0,front*.005,.091),Vector3(.097,.001,.171))
			_box(st,Color("5f3540"),Vector3(0,front*.006,.091),Vector3(.093,.001,.167))
			if key=="bill":
				_box(st,paper,Vector3(0,.005,.098),Vector3(.078,.002,.154))
				_box(st,ink,Vector3(0,.0065,.151),Vector3(.045,.001,.008))
				for j in 7:
					_box(st,ink,Vector3(.009,.0065,.136-j*.009),Vector3(.042,.001,.003))
					_box(st,ink,Vector3(-.022,.0065,.136-j*.009),Vector3(.012,.001,.003))
				_box(st,leather,Vector3(0,.008,.034),Vector3(.1,.006,.067))
		"card":
			_box(st,Color("1d94b8"),Vector3.ZERO,Vector3(.056,.003,.089))
			_box(st,gilt,Vector3(-.012,0,.027),Vector3(.014,.004,.012))
			_box(st,Color("d3fbff"),Vector3(0,0,.012),Vector3(.047,.004,.004))
	var material:=StandardMaterial3D.new()
	material.vertex_color_use_as_albedo=true
	material.vertex_color_is_srgb=true
	material.roughness=.77
	st.set_material(material)
	return st.commit()

static func _mesh(key:String) -> ArrayMesh:
	if not meshes.has(key):meshes[key]=_make_mesh(key)
	return meshes[key]

static func _part(parent:Node3D,key:String) -> MeshInstance3D:
	var part:=MeshInstance3D.new()
	part.mesh=_mesh(key)
	parent.add_child(part)
	return part

func _menu() -> void:
	book=_part(self,"spine")
	left=_part(book,"menu")
	right=_part(book,"inside")
	var title:=Label3D.new()
	left.add_child(title)
	title.text="MENU"
	title.font=UI.font(820,true)
	title.font_size=64
	title.pixel_size=.00049
	title.modulate=Color("ffdf9a")
	title.outline_size=0
	title.position=Vector3(.076,-.007,0)
	title.rotation.x=PI/2.

func update_detail(distance_squared:float) -> void:
	# Keep a one-metre overlap so small camera movements don't swap meshes.
	var far:=not detailed_only and distance_squared>(81. if _distant else 100.)
	if far==_distant:return
	_distant=far
	if book:_select_cover()

func _select_cover() -> void:
	# While folding, use the articulated book at any distance. At each
	# endpoint bake the actual page poses used by hand() into one surface.
	var key:="spine"
	if _distant:
		if _last_lift==0. and _last_opening==0.:key="closed"
		elif _last_lift==0. and _last_opening==1.:key="flat"
		elif _last_lift==1. and _last_opening==1.:key="held"
	if not meshes.has(key):
		var st:=SurfaceTool.new()
		st.append_from(meshes.spine,0,Transform3D.IDENTITY)
		st.append_from(_mesh("far_menu"),0,left.transform)
		st.append_from(_mesh("far_inside"),0,right.transform)
		st.set_material(meshes.spine.surface_get_material(0))
		meshes[key]=st.commit()
	if book.mesh==meshes[key]:return
	book.mesh=meshes[key]
	left.visible=key=="spine"
	right.visible=left.visible

func _bill() -> void:
	presenter=_part(self,"bill")
	flap=_part(presenter,"flap")
	flap.position.z=.182
	card=_part(presenter,"card")

func setup(aim:Transform3D,place_distance:float,identity:String) -> void:
	transform=aim
	reach=place_distance
	landed=Vector3(.076,.769,reach)
	var seed_value:=hash(identity)
	variation=float(seed_value%997)/997.
	lays_flat=seed_value%2==0
	hide()

static func service(party:Dictionary,tasks:Array,now:int) -> Dictionary:
	var phase:String=party.get("servicePhase","")
	for task in tasks:
		if task.get("partyId")!=party.id:continue
		var ctx:Dictionary=task.get("context",{})
		if ctx.get("reorderStage") or ctx.get("guestChallenge"):continue
		match task.get("activityId"):
			"server-contextual-greeting":
				return {"mode":"menu","ready":task.get("phaseIndex",0)>0 or ctx.get("drinkReady",false)}
			"server-split-payment":
				# In walkable service the check reaches the table with the server.
				if task.get("stop"):
					if task.stop.get("objectIds") or task.get("state")=="open":return {}
					return {"mode":"bill","age":maxf(0.,float(task.get("elapsedMs",0))*.001)}
				return {"mode":"bill","age":maxf(0.,(now-int(task.get("createdAt",now)))*.001)}
			"server-seat-order":
				if ctx.get("part")=="refill":return {}
				return {"mode":"menu","ready":true}
			"server-delivery-seat-match":
				if ctx.get("drinkOnly") and ctx.get("part")!="refill":return {"mode":"menu"}
	if phase in ["server-contextual-greeting","server-beverage-discovery","server-seat-order"]:
		return {"mode":"menu"}
	return {}

var handed:=false
var out_of_reach:=false
var landed:=Vector3.ZERO
var opening:=1.
func place_menu(drop:Dictionary) -> void:
	if handed:return
	handed=true
	out_of_reach=Vector2(drop.x,drop.z).length()>245.
	seated=0.
	if not book:_menu()
	# Once close enough, the guest can read while the host serves the next seat.
	mode="menu"
	landed=Vector3(.076,.769+.019*int(drop.get("stack",0)),reach)+basis.inverse()*Vector3(drop.x,0.,drop.z)*.001
	lift=0.
	opening=0.
	_pose_menu(0.)
	show()

func sync(state:Dictionary,lead:bool,meal:bool) -> void:
	out_of_reach=false
	var next:String=state.get("mode","")
	if (next=="bill" and not lead) or (next=="menu" and meal):next=""
	var down:bool=state.get("ready",false)
	if mode!=next or down!=ready_to_order:
		phase_age=0.
		mode=next
		ready_to_order=down
	if mode=="bill":phase_age=maxf(phase_age,float(state.age))

func animate(delta:float,sitting:bool,t:float) -> void:
	if out_of_reach:return
	if not sitting:
		if opening==0. and mode=="menu":return
		hide()
		return
	seated+=delta
	phase_age+=delta
	visible=not mode.is_empty()
	if book:book.visible=mode=="menu"
	if presenter:presenter.visible=mode=="bill"
	if mode=="menu":
		if not book:_menu()
		# Each guest opens at their own pace. A few finish reading a little
		# later than their companions after the meal order becomes available.
		var reading:=seated>.45+variation*.85 and (not ready_to_order or phase_age<.25+pow(variation,4)*3.1)
		lift=move_toward(lift,1. if reading else 0.,delta*1.65)
		if reading:opening=minf(1.,opening+delta*2.3)
		_pose_menu(t)
	else:lift=0.
	if mode=="bill":
		if not presenter:_bill()
		var paid:=smoothstep(3.+variation*3.,3.8+variation*3.,phase_age)
		if paid==_last_paid:return
		_last_paid=paid
		var flat:=paid if lays_flat else 0.
		presenter.position=Vector3(-.186,.769,maxf(.36,reach-.065))
		presenter.rotation.x=lerpf(-1.32,0.,flat)
		# Two feet on the table when tented. Fold closed as it is laid down.
		flap.rotation.x=lerpf(2.64,PI,flat)
		flap.visible=flat<.96
		card.visible=paid>0.
		card.position=Vector3(.008,.014,.145+.024*paid)

func _pose_menu(t:float) -> void:
	var changed:=_last_lift!=lift or _last_opening!=opening
	if not changed and lift==0.:return
	var amount:=smoothstep(0.,1.,lift)
	var unfolded:=smoothstep(0.,1.,opening)
	var pos:=landed.lerp(Vector3(lerpf(-.04,0.,amount),.768+amount*(.206+.009*sin(t*1.6)),lerpf(reach-.002,.316,amount)),unfolded)
	book.transform=Transform3D(Basis(Vector3.RIGHT,-amount*(1.07+.05*cos(t))),pos)
	# A held book continues to sway. Its fold and the grip points stay put.
	if not changed:return
	_last_lift=lift
	_last_opening=opening
	left.position.y=.016*(1.-unfolded)
	left.rotation.z=lerpf(PI,amount*.26,unfolded)
	right.rotation=Vector3(0,PI,amount*.26)
	_select_cover()

func hand(side:String) -> Vector3:
	var page:=left if side=="_L" else right
	return book.transform*(page.transform*Vector3(.151,.001,-.044 if side=="_L" else .044))
