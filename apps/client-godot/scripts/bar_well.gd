extends "res://scripts/service_props.gd"
## Both faces of a working bar. All the cabinetry and trim share one mesh.
## Bottles and the jar keep pivots for the player's pour and blend gestures.
var dispenser:=preload("res://scripts/dispenser_art.gd").new()
const Glass=preload("res://scripts/table_glass.gd")
const Orders=preload("res://scripts/bar_tickets.gd")
const Hitches=preload("res://scripts/frame_hitches.gd")
const NAVY:="173442"
const ENAMEL:="22636a"
const BRASS:="e8b05b"
const OAK:="9f5334"
const WOOD:="62382d"
const STEEL:="a1b8bf"
const GLINT:="d0eaeb"
const DARK:="102632"
const CREAM:="fff0c8"
const GLASS:="87c5d3"
# Coplanar rubber mats must not overlap even at a grazing camera angle.
const BOTTLE_PAD:=AABB(Vector3(-.9125,.94,-.1875),Vector3(.951,.02,.135))
const MIX_PAD:=AABB(Vector3(-.31,.94,-.04),Vector3(.7,.02,.43))
const ICE_BIN:=Vector3(-.65,.94,.21)
const BOTTLES:=["174d49","953b31","bb7428","366893","663f69","2f7060","d5844f"]
const LABELS:=["fdf0c9","ffd987","68342b","cedecb","faead6","eea461","6b2e23"]
var stations:={}
var displayed:={}
var orders:Orders
var training:={}

func reconnect() -> void:
	if is_instance_valid(orders):orders.silence()

func _block(p:Vector3,size:Vector3,paint:String) -> void:
	_part("box",p,size*.5,paint)

func _disc(p:Vector3,r:float,h:float,paint:String) -> void:
	_part("disk",p,Vector3(r,h*.5,r),paint)

func _slot(i:int) -> Vector3:
	# Number along the runner-facing lip. Alternate depths without moving a pad.
	return Vector3(.8-.211*(i>>1)-.076*(i%2),1.052,-.406 if i%2==0 else -.278)

func _rail() -> void:
	_block(Vector3(.445,.965,-.342),Vector3(.91,.05,.277),WOOD)
	_block(Vector3(.445,1.007,-.342),Vector3(.93,.062,.282),ENAMEL)
	_block(Vector3(.445,1.04,-.342),Vector3(.94,.008,.29),BRASS)
	_block(Vector3(.445,1.045,-.342),Vector3(.912,.002,.262),DARK)
	for i in 8:
		var p:=_slot(i)
		_disc(p-Vector3.UP*.003,.061,.004,BRASS)
		_disc(p,.056,.002,NAVY)
		# Inlaid brass numerals face out from the lip of the rail.
		var marks:String=["bc","abdeg","abcdg","bcfg","acdfg","acdefg","abc","abcdefg"][i]
		for j in marks.length():
			var s:Vector2=[Vector2(0,1),Vector2(-1,.5),Vector2(-1,-.5),Vector2(0,-1),Vector2(1,-.5),Vector2(1,.5),Vector2.ZERO]["abcdefg".find(marks[j])]
			_block(Vector3(p.x+s.x*.013,1.006+s.y*.021,-.484),
				Vector3(.029,.005,.003) if s.x==0 else Vector3(.005,.024,.003),CREAM)

func _glass_rack() -> void:
	_block(Vector3(-.51,.966,-.329),Vector3(.84,.05,.23),NAVY)
	for j in 2:
		for i in 7:
			var p:=Vector3(-.85+i*.112,.992,-.38+.103*j)
			_part("rim",p+Vector3.UP*.004,Vector3(.042,.042,.042),GLINT)
			_part("tumbler",p+Vector3.UP*.05,Vector3(.039,.05,.039),GLASS if i%2 else "98d7db",Vector3(PI,0,0))
			_part("box",p+Vector3(.019,.051,.027),Vector3(.002,.041,.002),GLINT,Vector3(-.06,0,0))
			_disc(p+Vector3.UP*.103,.032,.007,GLINT)
	for z in [-.44,-.215]:
		_block(Vector3(-.51,1.024,z),Vector3(.842,.014,.017),BRASS)
	for x in [-.92,-.096]:
		_block(Vector3(x,1.,-.329),Vector3(.017,.06,.24),ENAMEL)

func _cold_well() -> void:
	var base:=ICE_BIN
	_block(base+Vector3.UP*.009,Vector3(.491,.018,.391),STEEL)
	_block(base+Vector3.UP*.017,Vector3(.455,.008,.352),GLINT)
	_block(base+Vector3.UP*.021,Vector3(.433,.003,.335),"24465b")
	_disc(base+Vector3(0.,.024,0.),.045,.004,STEEL)
	for i in 7:
		var angle:=TAU*i/7.
		_disc(base+Vector3(.026*cos(angle),.027,.026*sin(angle)),.006,.003,DARK)
	# Keep the handle on its hook when the bin runs dry.
	_block(base+Vector3(-.23,.039,.04),Vector3(.067,.057,.172),STEEL)
	_part("bowl",base+Vector3(-.23,.08,.02),Vector3(.048,.028,.06),GLINT)
	_part("bowl",base+Vector3(-.23,.087,.02),Vector3(.043,.024,.056),STEEL)
	_part("button",base+Vector3(-.23,.079,.147),Vector3(.011,.092,.011),GLINT,Vector3(PI/2,0,0))

func _cubes(count:int) -> ArrayMesh:
	var key:="ice%d"%count
	if meshes.has(key):return meshes[key]
	_start()
	# One cube per serving. Distribute successive scoops across the pan.
	for i in count:
		var cell:=(13*i)%36
		var p:=Vector3((cell%6-2.5)*.064,.048+.003*(i%3),(floorf(cell/6.)-2.5)*.052)
		var tilt:=Vector3(.078*i,i*1.46,.163*i)
		_part("box",p,Vector3(.027,.021,.022),[GLINT,"7eb4c8","99c8d6"][i%3],tilt)
		_part("box",p+Basis.from_euler(tilt).y*.021,Vector3(.021,.001,.019),CREAM,tilt)
	return _finish(key)

func _glass_fragments() -> ArrayMesh:
	if meshes.has("fragments"):return meshes.fragments
	_start()
	for i in 9:
		var p:=Vector3((i%3-1)*.128+sin(i*2.4)*.029,.063,(floorf(i/3.)-1.)*.098)
		var tilt:=Vector3(1.02+i*.24,i*.711,-.21*i)
		var length:=.048+.008*(i%3)
		_part("wedge",p,Vector3(.034,.008,length),["126978","0a5553","b64834"][i%3],tilt)
		_part("wedge",p+Basis.from_euler(tilt).y*.009,Vector3(.03,.001,length*.86),"8ce9df" if i%3!=2 else "ff9a69",tilt)
	var end:=Vector3(-.037,.076,.082)
	_part("rim",end,Vector3(.036,.06,.036),"176564",Vector3(1.19,0.,.37))
	_part("tumbler",end+Vector3(.009,-.006,-.026),Vector3(.033,.028,.033),"149080",Vector3(1.19,0.,.37))
	return _finish("fragments")

func _hazard() -> ArrayMesh:
	if meshes.has("hazard"):return meshes.hazard
	_start()
	# A camera-facing skull with stepped cheekbones, inset eye sockets
	# and a coral outline. It stays above this well through every refill.
	_part("ball",Vector3(0,.026,-.026),Vector3(.136,.123,.042),"d94233")
	_part("ball",Vector3(0,.031,.005),Vector3(.111,.097,.028),CREAM)
	_block(Vector3(0,-.058,-.018),Vector3(.157,.084,.034),"d94233")
	_block(Vector3(0,-.042,.011),Vector3(.127,.067,.027),CREAM)
	for side:float in [-1.,1.]:
		_part("ball",Vector3(side*.05,.026,.032),Vector3(.034,.037,.012),DARK)
		_part("ball",Vector3(side*.066,-.014,.019),Vector3(.034,.022,.008),CREAM)
		_part("box",Vector3(side*.008,-.014,.031),Vector3(.007,.012,.006),DARK,Vector3(0.,0.,side*.33))
	for i in 3:_block(Vector3((i-1)*.035,-.066,.027),Vector3(.009,.031,.006),DARK)
	for i in 2:
		for side:float in [-1.,1.]:
			_part("box",Vector3(side*.021,-.137+i*.027,0.),Vector3(.03,.009,.009),"ff634b",Vector3(0.,0.,side*.57))
	var marker:=_finish("hazard")
	var mat:=marker.surface_get_material(0) as StandardMaterial3D
	mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	return marker

func _ice_state(model:Node3D,state:Dictionary) -> void:
	var broken:bool=state.get("crackedAt",0)>0
	var hot:=clampi(int(state.get("hotLeft",0)),0,3) if broken else 0
	var count:=clampi(roundi(36.*state.get("remaining",36)/maxf(1.,state.get("capacity",36))),0,36)
	# Contaminated ice is no longer usable stock. Each hot bucket melts
	# another third, then the empty drain is visible until the first refill.
	if hot:count=hot*12
	var stamp:=Vector3i(count,hot,int(broken))
	if model.get_meta("well_ice",Vector3i(-1,-1,-1))==stamp:return
	model.set_meta("well_ice",stamp)
	var pan:=model.get_node_or_null("IceCubes") as MeshInstance3D
	if not pan:pan=_piece(model,"IceCubes",ICE_BIN,_cubes(maxi(1,count)))
	pan.visible=count>0
	if count:pan.mesh=_cubes(count)
	var pieces:=model.get_node_or_null("GlassShards") as MeshInstance3D
	if hot and not pieces:pieces=_piece(model,"GlassShards",ICE_BIN,_glass_fragments())
	if pieces:pieces.visible=hot>0
	var warning:=model.get_node_or_null("GlassHazard") as MeshInstance3D
	if broken and not warning:
		warning=_piece(model,"GlassHazard",ICE_BIN+Vector3.UP*.422,_hazard())
		warning.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if warning:warning.visible=broken

# The casing, cutter, controls and mounting hardware are all part of the
# existing counter draw. Only the moving paper and screen need extra meshes.
func _printer() -> void:
	var p:Vector3=Orders.SLOT
	_block(p+Vector3(0,-.15,.011),Vector3(.17,.021,.192),DARK)
	_block(p+Vector3(0,-.088,.011),Vector3(.192,.114,.203),NAVY)
	_block(p+Vector3(0,-.086,.011),Vector3(.194,.095,.206),ENAMEL)
	_block(p+Vector3(0,-.036,.011),Vector3(.193,.006,.202),BRASS)
	_block(p+Vector3(0,-.023,.011),Vector3(.191,.022,.2),DARK)
	_block(p+Vector3(0,-.012,-.044),Vector3(.183,.019,.076),NAVY)
	_block(p+Vector3(0,-.012,.05),Vector3(.183,.019,.084),NAVY)
	_block(p+Vector3(0,-.008,.01),Vector3(.153,.016,.006),STEEL)
	# Feed button, paper roll release and status lens.
	_block(p+Vector3(-.05,-.002,.055),Vector3(.054,.006,.025),BRASS)
	for i in 3:_block(p+Vector3(-.063+.013*i,.001,.055),Vector3(.003,.002,.016),WOOD)
	_block(p+Vector3(0,-.082,.117),Vector3(.105,.028,.009),DARK)
	_block(p+Vector3(0,-.078,.122),Vector3(.082,.006,.006),BRASS)
	_disc(p+Vector3(.06,-.002,.054),.012,.006,DARK)
	_disc(p+Vector3(.06,.001,.054),.007,.004,"79efd2")
	for side in [-1.,1.]:
		for i in 6:_block(p+Vector3(side*.097,-.09,-.06+i*.016),Vector3(.003,.04,.006),DARK)

func _display() -> void:
	var p:Vector3=Orders.SCREEN
	var tilt:=Vector3(Orders.TILT,0,0)
	var post:=Vector3(-.967,0,-.359)
	_disc(post+Vector3.UP*.953,.032,.026,BRASS)
	_disc(post+Vector3.UP*1.227,.019,.524,NAVY)
	_disc(post+Vector3.UP*1.475,.024,.018,BRASS)
	_block(Vector3(-.82,1.494,-.395),Vector3(.32,.032,.044),NAVY)
	_part("button",Vector3(p.x,1.494,-.39),Vector3(.048,.037,.048),STEEL,Vector3(PI/2,0,0))
	var normal:=Basis.from_euler(tilt).z
	_part("box",p-normal*.043,Vector3(.274,.147,.019),NAVY,tilt)
	_part("box",p-normal*.025,Vector3(.29,.166,.014),BRASS,tilt)
	_part("box",p-normal*.012,Vector3(.292,.168,.011),DARK,tilt)
	for i in 10:
		_part("box",p+Basis.from_euler(tilt)*Vector3(.148+i*.011,.07,-.062),
			Vector3(.002,.036,.002),DARK,tilt)

func _counter(digital:bool) -> ArrayMesh:
	var key:="bar-display" if digital else "bar"
	if meshes.has(key):return meshes[key]
	_start()
	for x in [-.83,.83]:
		for z in [-.345,.345]:_disc(Vector3(x,.06,z),.044,.12,DARK)
	_block(Vector3(0,.49,0),Vector3(1.91,.79,.88),WOOD)
	_block(Vector3(0,.16,0),Vector3(1.926,.081,.893),OAK)
	_block(Vector3(0,.205,0),Vector3(1.93,.012,.896),BRASS)
	# Runner side, walnut panels and a brass foot rail.
	for i in 5:
		var x:=(i-2)*.37
		_block(Vector3(x,.548,-.447),Vector3(.335,.579,.026),OAK)
		_block(Vector3(x,.548,-.462),Vector3(.303,.55,.009),WOOD)
		_block(Vector3(x,.548,-.47),Vector3(.285,.53,.012),ENAMEL)
	_block(Vector3(0,.18,-.477),Vector3(1.86,.023,.021),BRASS)
	# Cold storage, drawers and a vent on the staff side.
	for i in 2:
		var x:=-.596+i*.57
		_block(Vector3(x,.542,.45),Vector3(.551,.633,.042),NAVY)
		_block(Vector3(x,.542,.473),Vector3(.493,.566,.012),ENAMEL)
		_block(Vector3(x+(.171 if i==0 else -.171),.637,.487),Vector3(.021,.237,.017),BRASS)
	for i in 3:
		var y:=.338+i*.205
		_block(Vector3(.507,y,.46),Vector3(.768,.187,.048),OAK)
		_block(Vector3(.507,y+.028,.492),Vector3(.208,.022,.012),BRASS)
	for i in 8:_block(Vector3(-.957,.33+.035*i,.0),Vector3(.008,.015,.53),DARK)
	_block(Vector3(0,.877,0),Vector3(1.984,.035,.975),BRASS)
	_block(Vector3(0,.916,0),Vector3(2.,.048,1.),STEEL)
	_block(BOTTLE_PAD.get_center(),BOTTLE_PAD.size,DARK)
	_block(MIX_PAD.get_center(),MIX_PAD.size,NAVY)
	for i in 12:
		_block(Vector3(-.238+i*.05,.961,MIX_PAD.get_center().z),Vector3(.004,.002,.38),DARK)
	_rail()
	_glass_rack()
	_cold_well()
	# Motor base, dial and lights sit below a removable blender jar.
	_block(Vector3(.68,.999,.10),Vector3(.247,.118,.266),DARK)
	_block(Vector3(.68,1.006,.10),Vector3(.255,.075,.273),ENAMEL)
	_disc(Vector3(.68,1.069,.1),.099,.022,NAVY)
	_part("button",Vector3(.66,1.006,.247),Vector3(.027,.013,.027),BRASS,Vector3(PI/2,0,0))
	for i in 3:_block(Vector3(.72+i*.019,1.006,.238),Vector3(.01,.016,.005),"83e2d3" if i==0 else GLINT)
	_printer()
	if digital:_display()
	return _finish(key)

func _jar() -> ArrayMesh:
	if meshes.has("jar"):return meshes.jar
	_start()
	_disc(Vector3(0,-.092,0),.071,.016,STEEL)
	_part("tumbler",Vector3.ZERO,Vector3(.089,.086,.089),GLASS)
	_part("ring",Vector3(.101,0,0),Vector3(.045,.031,.072),GLINT,Vector3(PI/2.,0,0))
	for i in 5:
		_block(Vector3(-.014,-.041+.025*i,.079+.002*i),Vector3(.037 if i%2==0 else .021,.005,.006),GLINT)
	_disc(Vector3(0,.092,0),.096,.015,NAVY)
	_disc(Vector3(0,.101,0),.045,.009,BRASS)
	return _textured("jar","glazed")

func _bottle(i:int) -> ArrayMesh:
	var key:="bottle%d"%i
	if meshes.has(key):return meshes[key]
	_start()
	_disc(Vector3(0,.087,0),.042,.17,BOTTLES[i])
	_part("ball",Vector3(0,.17,0),Vector3(.042,.033,.042),BOTTLES[i])
	_disc(Vector3(0,.237,0),.017,.099,BOTTLES[i])
	_disc(Vector3(0,.268,0),.019,.026,BRASS)
	_disc(Vector3(0,.291,0),.019,.023,WOOD)
	_disc(Vector3(0,.304,0),.01,.011,STEEL)
	_disc(Vector3(0,.095,0),.043,.096,LABELS[i])
	_disc(Vector3(0,.139,0),.044,.007,BRASS)
	_disc(Vector3(0,.051,0),.044,.007,BRASS)
	_part("button",Vector3(0,.096,.042),Vector3(.02,.003,.021),BOTTLES[i],Vector3(PI/2.,0,0))
	_block(Vector3(.029,.091,.032),Vector3(.004,.152,.003),GLINT)
	return _textured(key,"glazed")

func _piece(parent:Node3D,key:String,at:Vector3,mesh:ArrayMesh) -> MeshInstance3D:
	var part:=MeshInstance3D.new()
	part.name=key
	parent.add_child(part)
	part.position=at
	part.mesh=mesh
	return part

func place(parent:Node3D,at:Vector3,rank:=1) -> Node3D:
	var digital:=rank>=2
	var model:=_piece(parent,"BarWell",at,_counter(digital))
	dispenser.mount(model,10 if rank>=5 else 4)
	_ice_state(model,{})
	if not meshes.has("receipt"):meshes.receipt=Orders.strip()
	_piece(model,"Receipt",Orders.SLOT,meshes.receipt).hide()
	if digital:
		var panel:=MeshInstance3D.new()
		panel.name="OrderDisplay"
		var glass:=QuadMesh.new()
		glass.size=Orders.SIZE
		panel.mesh=glass
		panel.position=Orders.SCREEN
		panel.rotation.x=Orders.TILT
		panel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.add_child(panel)
		panel.hide()
	for i in 7:_piece(model,"Bottle%d"%i,Vector3(-.84+i*.135,.96,-.12),_bottle(i))
	_piece(model,"BlenderJar",Vector3(.68,1.18,.10),_jar())
	var pad:=Marker3D.new()
	pad.name="MixGlass"
	pad.position=Vector3(.04,.96,.16)
	model.add_child(pad)
	var rail:=[]
	for i in 8:
		var cup:=Glass.new()
		cup.name="Pickup%d"%(i+1)
		model.add_child(cup)
		cup.position=_slot(i)
		cup.hide()
		rail.append(cup)
	model.set_meta("rail",rail)
	return model

# One folded ticket per coaster, angled toward the runner. The same
# lettering and glass identity drive the in-world label and the pickup.
func pass_ticket(cup:Node3D,title:String,where:String,offset:Vector3,front:float) -> void:
	var label:=cup.get_node_or_null("PassSlip/Seat") as Label3D
	if not label:
		if not meshes.has("pass_slip"):
			_start()
			_block(Vector3.ZERO,Vector3(.103,.002,.073),"fff4d9")
			_block(Vector3(0,.0014,-.031),Vector3(.093,.0005,.005),ENAMEL)
			for i in 13:
				_block(Vector3(-.042+i*.007,.0014,.029),Vector3(.002 if i%3 else .004,.0005,.008),DARK)
			meshes.pass_slip=_textured("pass_slip","paper")
		var paper:=_piece(cup,"PassSlip",offset,meshes.pass_slip)
		paper.rotation=Vector3(.78,PI if front<0 else 0.,0.)
		label=Label3D.new()
		label.name="Seat"
		label.font=preload("res://scripts/atlas_ui.gd").font(790)
		label.font_size=42
		label.outline_size=0
		label.modulate=Color("172734")
		label.rotation.x=-PI*.5
		label.position=Vector3(0,.002,-.001)
		label.double_sided=false
		paper.add_child(label)
	var caption:=title+"\n"+where
	if caption!=label.text:
		label.text=caption
		var bounds:=label.font.get_multiline_string_size(caption,HORIZONTAL_ALIGNMENT_CENTER,-1.,42)
		label.pixel_size=minf(.092/bounds.x,.049/bounds.y)
	cup.set_meta("ticket",title+"  ·  "+where)

func sync(view,data:Dictionary) -> void:
	if not stations:
		displayed.clear()
		if is_instance_valid(orders):
			orders.queue_free()
			orders=null
		return
	var occupied:={}
	var before:=Time.get_ticks_usec()
	var bar:Dictionary=data.get("bar",{})
	for id in stations:
		if stations[id]:_ice_state(stations[id][0].get_parent(),bar.get("ice",{}).get(id,{}))
	before=Hitches.record(&"bar_ice",before)
	if bar.has("tickets") and not is_instance_valid(orders):
		orders=Orders.new()
		view.add_child(orders)
	if is_instance_valid(orders):
		orders.training=training
		orders.sync(view,data,stations)
	before=Hitches.record(&"bar_tickets",before)
	for drink in bar.get("ready",[]):
		var well:String=drink.wellId
		var slot:=int(drink.slot)-1
		if not stations.has(well) or slot<0 or slot>=stations[well].size():continue
		var cup=stations[well][slot]
		occupied[cup]=true
		# The printer and ice run independently of the ready drinks. Compare
		# the actual presentation and pickup identity, even for a reused slot.
		if displayed.get(cup)==drink:continue
		displayed[cup]=drink.duplicate(true)
		cup.fill_bar(drink,6,view.serving_trays)
		var destination:="Open pour" if not drink.get("seat",1) else "%s · Seat %d"%[drink.get("tableLabel","Bar"),int(drink.get("seat",1))]
		pass_ticket(cup,drink.get("label",str(drink.drinkId).capitalize()),destination,Vector3(-.105 if slot%2==0 else .105,.03,0.),-1.)
		cup.set_meta("glass_id",drink.get("id",""))
	for cup in displayed.keys():
		if not occupied.has(cup):displayed.erase(cup)
	for cups in stations.values():
		for cup in cups:
			var show_cup:=occupied.has(cup)
			if cup.visible!=show_cup:cup.visible=show_cup
			if not show_cup and cup.has_meta("glass_id"):cup.remove_meta("glass_id")
	Hitches.record(&"bar_glasses",before)
