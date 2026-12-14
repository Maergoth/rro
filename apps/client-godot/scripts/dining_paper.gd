extends Node3D
## Seat-local props follow the public course and visible tickets. Reorders,
## sensing rolls and the customer's private choices never enter this layer.
const UI=preload("res://scripts/atlas_ui.gd")
static var meshes:Dictionary={}
var mode:=""
var book:Node3D
var left:MeshInstance3D
var right:MeshInstance3D
var presenter:Node3D
var flap:Node3D
var card:MeshInstance3D
var lift:=0.
var seated:=0.
var phase_age:=0.
var lateral:=0.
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

static func _make_mesh(key:String) -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cover:=Color("145451")
	var gilt:=Color("ffca6f")
	var paper:=Color("fff0cb")
	var print:=Color("55362b")
	var leather:=Color("392630")
	match key:
		"menu","inside":
			_box(st,cover,Vector3(.076,0,0),Vector3(.152,.009,.242))
			_box(st,gilt,Vector3(.076,-.005,0),Vector3(.135,.001,.225))
			_box(st,cover,Vector3(.076,-.006,0),Vector3(.129,.001,.219))
			for z in [-.035,.035]:
				_box(st,gilt,Vector3(.076,-.007,z),Vector3(.08,.001,.002))
			_box(st,paper,Vector3(.075,.005,0),Vector3(.144,.004,.231))
			var up:=1. if key=="menu" else -1.
			for j in 3:
				var z:=(.092-j*.069)*up
				_box(st,Color("ab442d"),Vector3(.077,.0075,z),Vector3(.082,.001,.008))
				for i in 4:
					var line:=z-(.015+i*.011)*up
					_box(st,print,Vector3(.076+.010*up,.0075,line),Vector3(.078-.008*(i%3),.001,.0033))
					_box(st,print,Vector3(.076-.048*up,.0075,line),Vector3(.019,.001,.0033))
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
				_box(st,print,Vector3(0,.0065,.151),Vector3(.045,.001,.008))
				for j in 7:
					_box(st,print,Vector3(.009,.0065,.136-j*.009),Vector3(.042,.001,.003))
					_box(st,print,Vector3(-.022,.0065,.136-j*.009),Vector3(.012,.001,.003))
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

static func _part(parent:Node3D,key:String) -> MeshInstance3D:
	if not meshes.has(key):meshes[key]=_make_mesh(key)
	var part:=MeshInstance3D.new()
	part.mesh=meshes[key]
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

func _bill() -> void:
	presenter=_part(self,"bill")
	flap=_part(presenter,"flap")
	flap.position.z=.182
	card=_part(presenter,"card")

func setup(aim:Transform3D,offset:float,identity:String) -> void:
	transform=aim
	lateral=offset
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
	landed=Vector3(lateral+.076,.769+.019*int(drop.get("stack",0)),.425)+basis.inverse()*Vector3(drop.x,0.,drop.z)*.001
	opening=0.
	book.position=landed
	left.rotation.z=PI
	left.position.y=.016
	right.rotation=Vector3(0,PI,0)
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
		var amount:=smoothstep(0.,1.,lift)
		if reading:opening=minf(1.,opening+delta*2.3)
		var unfolded:=smoothstep(0.,1.,opening)
		book.position=landed.lerp(Vector3(lerpf(lateral-.04,0.,amount),.768+amount*(.206+.009*sin(t*1.6)),.423-amount*.107),unfolded)
		book.rotation.x=-amount*(1.07+.05*cos(t))
		left.position.y=.016*(1.-unfolded)
		left.rotation.z=lerpf(PI,amount*.26,unfolded)
		right.rotation=Vector3(0,PI,amount*.26)
	else:lift=0.
	if mode=="bill":
		if not presenter:_bill()
		var paid:=smoothstep(3.+variation*3.,3.8+variation*3.,phase_age)
		var flat:=paid if lays_flat else 0.
		presenter.position=Vector3(lateral-.186,.769,.36)
		presenter.rotation.x=lerpf(-1.32,0.,flat)
		# Two feet on the table when tented. Fold closed as it is laid down.
		flap.rotation.x=lerpf(2.64,PI,flat)
		flap.visible=flat<.96
		card.visible=paid>0.
		card.position=Vector3(.008,.014,.145+.024*paid)

func hand(side:String) -> Vector3:
	var page:=left if side=="_L" else right
	return book.transform*(page.transform*Vector3(.151,.001,-.044 if side=="_L" else .044))
