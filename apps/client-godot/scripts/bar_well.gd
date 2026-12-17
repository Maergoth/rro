extends "res://scripts/service_props.gd"
## Both faces of a working bar. All the cabinetry and trim share one mesh.
## Bottles and the jar keep pivots for the player's pour and blend gestures.
const Glass=preload("res://scripts/table_glass.gd")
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
const BOTTLES:=["174d49","953b31","bb7428","366893","663f69","2f7060","d5844f"]
const LABELS:=["fdf0c9","ffd987","68342b","cedecb","faead6","eea461","6b2e23"]
var stations:={}

func _block(p:Vector3,size:Vector3,paint:String) -> void:
	_part("box",p,size*.5,paint)

func _disc(p:Vector3,r:float,h:float,paint:String) -> void:
	_part("disk",p,Vector3(r,h*.5,r),paint)

func _slot(i:int) -> Vector3:
	# Slot one is on the runner's left as they face the bar.
	return Vector3(.76-.21*i,1.05,-.33)

func _rail() -> void:
	_block(Vector3(.445,.965,-.342),Vector3(.91,.05,.277),WOOD)
	_block(Vector3(.445,1.007,-.342),Vector3(.93,.062,.282),ENAMEL)
	_block(Vector3(.445,1.04,-.342),Vector3(.94,.008,.29),BRASS)
	_block(Vector3(.445,1.045,-.342),Vector3(.912,.002,.262),DARK)
	for i in 4:
		var p:=_slot(i)
		_disc(p-Vector3.UP*.002,.084,.004,BRASS)
		_disc(p-Vector3.UP*.0005,.079,.002,NAVY)
		# Inlaid brass numerals face out from the lip of the rail.
		var marks:String=["bc","abdeg","abcdg","bcfg"][i]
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
	var base:=Vector3(-.65,.94,.21)
	_block(base+Vector3.UP*.009,Vector3(.491,.018,.391),STEEL)
	_block(base+Vector3.UP*.017,Vector3(.455,.008,.352),GLINT)
	_block(base+Vector3.UP*.021,Vector3(.433,.003,.335),"24465b")
	for i in 24:
		var p:=base+Vector3((i%6-2.5)*.069,.035+.005*(i%3),(floorf(i/6.)-1.5)*.077)
		_part("box",p,Vector3(.03,.021,.032),[GLINT,"7eb4c8","99c8d6"][i%3],Vector3(.11*i,i*1.3,.26*i))
	# A stainless scoop resting at an angle, its handle toward the bartender.
	_part("bowl",base+Vector3(-.041,.069,.031),Vector3(.052,.029,.066),STEEL,Vector3(0,.6,0))
	_part("button",base+Vector3(.033,.069,.14),Vector3(.011,.102,.011),GLINT,Vector3(PI/2,.6,0))

func _counter() -> ArrayMesh:
	if meshes.has("bar"):return meshes.bar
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
	_block(Vector3(-.437,.95,-.12),Vector3(.951,.02,.135),DARK)
	_block(Vector3(.04,.95,.16),Vector3(.7,.02,.46),NAVY)
	for i in 12:
		_block(Vector3(-.238+i*.05,.961,.16),Vector3(.004,.002,.38),DARK)
	_rail()
	_glass_rack()
	_cold_well()
	# Motor base, dial and lights sit below a removable blender jar.
	_block(Vector3(.68,.999,.10),Vector3(.247,.118,.266),DARK)
	_block(Vector3(.68,1.006,.10),Vector3(.255,.075,.273),ENAMEL)
	_disc(Vector3(.68,1.069,.1),.099,.022,NAVY)
	_part("button",Vector3(.66,1.006,.247),Vector3(.027,.013,.027),BRASS,Vector3(PI/2,0,0))
	for i in 3:_block(Vector3(.72+i*.019,1.006,.238),Vector3(.01,.016,.005),"83e2d3" if i==0 else GLINT)
	return _finish("bar")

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
	return _finish("jar")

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
	return _finish(key)

func _piece(parent:Node3D,key:String,at:Vector3,mesh:ArrayMesh) -> MeshInstance3D:
	var part:=MeshInstance3D.new()
	part.name=key
	parent.add_child(part)
	part.position=at
	part.mesh=mesh
	return part

func place(parent:Node3D,at:Vector3) -> Node3D:
	var model:=_piece(parent,"BarWell",at,_counter())
	for i in 7:_piece(model,"Bottle%d"%i,Vector3(-.84+i*.135,.96,-.12),_bottle(i))
	_piece(model,"BlenderJar",Vector3(.68,1.18,.10),_jar())
	var pad:=Marker3D.new()
	pad.name="MixGlass"
	pad.position=Vector3(.04,.96,.16)
	model.add_child(pad)
	var rail:=[]
	for i in 4:
		var cup:=Glass.new()
		cup.name="Pickup%d"%(i+1)
		model.add_child(cup)
		cup.position=_slot(i)
		cup.hide()
		rail.append(cup)
	model.set_meta("rail",rail)
	return model

func sync(view,data:Dictionary) -> void:
	if not stations:return
	var occupied:={}
	var bar:Dictionary=data.get("bar",{})
	for drink in bar.get("ready",[]):
		var well:String=drink.wellId
		var slot:=int(drink.slot)-1
		if not stations.has(well) or slot<0 or slot>3:continue
		var cup=stations[well][slot]
		occupied[cup]=true
		cup.fill_bar(drink,6,view.serving_trays)
	for cups in stations.values():
		for cup in cups:cup.visible=occupied.has(cup)
