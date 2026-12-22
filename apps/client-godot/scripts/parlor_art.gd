extends "res://scripts/service_props.gd"
## The same authored units are used at both sites and in their previews.
const SIZES:={"pool-table":[5,3,.86],"dart-board":[2,1,1.98],"pinball":[2,3,1.88]}
const TITLES:={"pool-table":"Billiards","dart-board":"Darts","pinball":"Pinball"}
const DARK:="172131"
const EDGE:="272339"
const WOOD:="6b3529"
const TRIM:="af5b38"
const BRASS:="d79645"
const IVORY:="fff3c5"
const TEAL:="128580"
const RED:="eb5056"
const PINK:="f55a92"
const MINT:="6dfbe0"
const Board=preload("res://scripts/parlor_dartboard.gd")
const Finish=preload("res://scripts/home_finish.gd")
const Relief=preload("res://runtime3d/surface_relief.gd")
const UI=preload("res://scripts/atlas_ui.gd")
var display:=UI.font(850,true)
var cabinet_material:ShaderMaterial

func refresh_surfaces(relief:Relief) -> void:
	if cabinet_material:cabinet_material=Finish.bind_pages(cabinet_material,relief)

# Cabinetry and playing surfaces share the same pages as their surroundings.
# The numbered balls and printed type are left clear for readability.
func _part(shape:String,at:Vector3,radii:Vector3,tint:String,angles:=Vector3.ZERO) -> void:
	var kind:=Finish.ENAMEL
	if tint in [BRASS,"adbfcb","92a3b0","c5d5d8","d3fbff"]:kind=Finish.ALLOY
	elif tint in [WOOD,TRIM,"e1b472","502640"]:kind=Finish.WOOD
	elif tint in [TEAL,"09595c","39734e","175c84","1a8b98","912c47"]:kind=Finish.CLOTH
	elif shape=="ball" or tint in [DARK,"101522","110f19"]:kind=Finish.PLAIN
	var high:=shape=="disk" and maxf(radii.x,radii.z)>.32
	if high and not parts.has("face"):
		var plate:=CylinderMesh.new()
		plate.radial_segments=80
		plate.rings=0
		plate.bottom_radius=1.
		plate.top_radius=1.
		parts.face=plate.get_mesh_arrays()
	surface.set_uv(Vector2(kind,1. if radii.y>maxf(radii.x,radii.z) else 0.))
	super._part("face" if high else shape,at,radii,tint,angles)
	surface.set_uv(Vector2.ZERO)

# Bake the type into the cabinet's single vertex-coloured mesh once. No
# per-glyph nodes, fonts in viewports or label updates in the world.
func letters(p:Vector3,caption:String,height:float,c:String,serif:=false,turn:=0.) -> void:
	# The same numbered faces and marquees recur across cabinet designs.
	# Keep their triangle data with the other reusable parts for this room.
	var key:=("serif/" if serif else "sans/")+caption
	if not parts.has(key):
		var mesh:=TextMesh.new()
		mesh.font=display if serif else ThemeDB.fallback_font
		mesh.text=caption
		mesh.font_size=48
		mesh.depth=0.
		mesh.curve_step=1.6
		var arrays:=mesh.get_mesh_arrays()
		if arrays.is_empty():return
		parts[key]=[arrays[Mesh.ARRAY_VERTEX],arrays[Mesh.ARRAY_INDEX],mesh.get_aabb()]
	var verts:PackedVector3Array=parts[key][0]
	var indices:PackedInt32Array=parts[key][1]
	var bounds:AABB=parts[key][2]
	var center:=bounds.get_center()
	var factor:=height/maxf(bounds.size.y,.001)
	var rotation:=Basis(Vector3.RIGHT,turn)
	surface.set_uv(Vector2.ZERO)
	surface.set_color(Color(c))
	surface.set_normal(rotation*Vector3.BACK)
	for i in indices:
		surface.add_vertex(p+rotation*(verts[i]-center)*factor)

static func register(ids:Dictionary,index:Dictionary) -> void:
	for sku in SIZES:
		ids[sku]=sku
		var s:Array=SIZES[sku]
		for key in [sku,sku+"-alt"]:
			index[key]={"id":sku,"key":key,"seats":[],"footprint":[s[0],s[1]],
				"min":[-s[0]*.25,-s[1]*.25,0.],"max":[s[0]*.25,s[1]*.25,s[2]]}

func box(p:Vector3,w:float,h:float,d:float,c:String,r:=Vector3.ZERO) -> void:
	_part("box",p,Vector3(w,h,d)*.5,c,r)

func disk(p:Vector3,r:float,h:float,c:String,upright:=false) -> void:
	_part("disk",p,Vector3(r,h*.5,r),c,Vector3(PI*.5 if upright else 0.,0,0))

func _pool() -> void:
	for x in [-.927,.927]:
		for z in [-.476,.476]:
			for ring in [[.034,.124,.061,DARK],[.081,.118,.036,BRASS],[.286,.098,.38,WOOD],
					[.465,.12,.041,BRASS],[.515,.137,.07,WOOD]]:
				disk(Vector3(x,ring[0],z),ring[1],ring[2],ring[3])
	for layer in [[.50,2.21,.08,1.22,DARK],[.594,2.27,.123,1.28,WOOD],[.652,2.31,.02,1.32,BRASS],
			[.698,2.4,.09,1.415,WOOD],[.747,2.33,.022,1.34,TEAL]]:
		box(Vector3(0,layer[0],0),layer[1],layer[2],layer[3],layer[4])
	_pool_rails(TRIM,"09595c",BRASS)

# The pockets, numbered rack, 301 wires and pinball playfield keep the
# same geometry when the household builds a different cabinet around them.
func _pool_rails(rail:String,cushion:String,pocket:String) -> void:
	for side in [-1.,1.]:
		# Inlaid apron and side sights. The dot pattern matches the long rails.
		box(Vector3(0,.538,side*.646),2.196,.011,.014,pocket)
		box(Vector3(1.138*side,.587,0),.022,.018,1.21,pocket)
		for end in [-1.,1.]:
			box(Vector3(end*.276,.598,side*.649),.03,.084,.022,pocket)
			disk(Vector3(end*.276,.598,side*.662),.007,.006,DARK,true)
		box(Vector3(1.139*side,.768,0),.144,.082,1.175,rail)
		for z in [-.24,0.,.24]:
			box(Vector3(1.139*side,.81,z),.018,.004,.018,IVORY,Vector3(0,.785,0))
		box(Vector3(1.063*side,.772,0),.041,.036,1.018,cushion)
		box(Vector3(0,.6,side*.645),.51,.073,.024,DARK)
		for n in 7:disk(Vector3((n-3)*.059,.593,.663*side),.024,.014,IVORY,true)
		for x in [-.558,.558]:
			box(Vector3(x,.768,side*.637),1.023,.082,.157,rail)
			box(Vector3(x,.772,side*.55),.947,.04,.048,cushion)
			for i in [-.265,0.,.265]:
				box(Vector3(x+i,.81,side*.639),.016,.004,.016,IVORY,Vector3(0,.785,0))
		for x in [-1.095,0.,1.095]:
			disk(Vector3(x,.765,side*.59),.107,.094,pocket)
			_part("rim",Vector3(x,.812,side*.59),Vector3(.101,.082,.101),pocket)
			disk(Vector3(x,.784,side*.59),.088,.061,"101522")
	var colors:=[IVORY,"ffcf29","216ccd",RED,"832b77","fa8e26","24744e","892121","15141f",IVORY]
	for i in [0,1,2,3,4,9,6,7,8,5]:
		var p:=Vector3(-.608,.792,.025)
		if i:
			var j:int=4 if i==9 else 8 if i==5 else i-1
			p.x=.45+.061*(floorf(float(j)/3.)+j%3-2)
			p.z=.0355*(floorf(float(j)/3.)-j%3)
		_part("ball",p,Vector3.ONE*.034,colors[i])
		if i==9:disk(p,.035,.024,"fcc943")
		if i:
			disk(p+Vector3.UP*.033,.011,.003,IVORY)
			letters(p+Vector3.UP*.035,str(i),.012,DARK,false,-PI*.5)
	box(Vector3(-.598,.76,-.683),.049,.035,.044,"384b95")
	_part("disk",Vector3(-.19,.824,.668),Vector3(.011,.715,.011),IVORY,Vector3(0,0,PI*.5))
	_part("disk",Vector3(-.76,.824,.668),Vector3(.016,.179,.016),DARK,Vector3(0,0,PI*.5))

func _darts() -> void:
	box(Vector3(0,.084,0),.932,.148,.435,WOOD)
	box(Vector3(0,.166,0),.895,.021,.397,BRASS)
	for x in [-.371,.371]:
		box(Vector3(x,.592,-.116),.092,.935,.11,WOOD)
		box(Vector3(x,.59,-.058),.039,.774,.008,BRASS)
	box(Vector3(0,1.445,-.097),.91,1.011,.148,WOOD)
	box(Vector3(0,1.445,-.019),.849,.936,.018,DARK)
	for y in [.952,1.944]:
		box(Vector3(0,y,-.017),.966,.056,.283,TRIM)
		box(Vector3(0,y,.126),.934,.013,.006,BRASS)
	_dart_face()

func _dart_face() -> void:
	var c:=Vector3(0,1.461,.027)
	disk(c,.417,.058,BRASS,true)
	disk(c,.408,.062,"110f19",true)
	# Match the 301 board's order and wire positions at cabinet scale.
	var ratio:=.33/170.
	for i in 20:
		var angle:=i*TAU/20.
		for bed in range(1,5):
			var rings:Array=[RED,"129575"] if bed%2==0 else [DARK,IVORY]
			surface.set_color(Color(rings[i%2]))
			surface.set_uv(Vector2(Finish.CLOTH,0))
			surface.set_normal(Vector3.BACK)
			for arc in 4:
				for k in [0,1,2,0,2,3]:
					var theta:float=angle-.154+.077*(arc+int(k>=2))
					var radius:float=Board.WIRES[bed+int(k in [1,2])]*ratio
					surface.add_vertex(c+Vector3(sin(theta),cos(theta),0)*radius+Vector3.BACK*.033)
		var out:=Vector3(sin(angle),cos(angle),0)
		letters(c+out*.366+Vector3.BACK*.034,str(Board.BEDS[i]),.041,IVORY)
		var divider:=angle+PI/20.
		box(c+Vector3(sin(divider),cos(divider),0)*.18+Vector3.BACK*.035,.0026,.303,.002,BRASS,Vector3(0,0,-divider))
	if not parts.has("wire"):
		var wire:=TorusMesh.new()
		wire.inner_radius=.994
		wire.outer_radius=1.006
		wire.rings=80
		wire.ring_segments=4
		parts.wire=wire.get_mesh_arrays()
	for band in range(2,6):
		var radius:float=Board.WIRES[band]*ratio
		_part("wire",c+Vector3.BACK*.034,Vector3(radius,.18,radius),BRASS,Vector3(PI*.5,0.,0.))
	disk(c+Vector3.BACK*.034,Board.WIRES[1]*ratio,.008,"158467",true)
	disk(c+Vector3.BACK*.04,Board.WIRES[0]*ratio,.008,RED,true)
	for i in 6:
		var pt:=Vector3((-.34 if i<3 else .234)+.053*(i%3),1.022,.092)
		disk(pt,.008,.109,BRASS)
		for ang in [0.,PI*.5]:
			box(pt+Vector3.UP*.058,.027,.041,.004,RED if i<3 else MINT,Vector3(0,ang,0))

func _harbor() -> void:
	box(Vector3(0,1.505,-.474),.845,.497,.03,"10223c")
	var sun:=Vector3(-.206,1.527,-.449)
	disk(sun,.172,.011,"ffba5e",true)
	for i in 6:
		var y:=.053-.027*i
		var chord:=sqrt(.168*.168-y*y)
		box(sun+Vector3(0,y,.008),2.*chord,.019,.003,"ff7561")
	for i in 12:
		var x:=.32*sin(i*89.3)
		box(Vector3(x,1.345-.027*(i%3),-.433+i*.002),.165,.006,.002,"497ab1" if i%2 else MINT)
	for i in 6:
		var p:=sun+Vector3(-.036,-.125+.044*i,.044)
		box(p,.103-i*.009,.044,.022,IVORY if i%2==0 else RED)
		if i%2==0:box(p+Vector3(.012,.002,.012),.012,.022,.003,DARK)
	var lantern:=sun+Vector3(-.036,.149,.054)
	box(lantern,.079,.048,.029,DARK)
	box(lantern+Vector3.BACK*.016,.051,.031,.006,"ffdd91")
	box(lantern+Vector3.UP*.029,.101,.015,.033,RED)
	box(lantern+Vector3.UP*.044,.063,.017,.027,RED)
	box(lantern+Vector3(.095,0,-.02),.141,.016,.008,IVORY)
	box(lantern+Vector3(-.081,0,-.02),.126,.016,.008,IVORY)
	letters(Vector3(.196,1.593,-.433),"HIGH",.1,IVORY,true)
	letters(Vector3(.196,1.453,-.433),"TIDE",.108,"ff7169",true)
	box(Vector3(0,1.135,-.47),.496,.144,.026,DARK)
	letters(Vector3(0,1.135,-.453),"00000000",.062,"ffbc4a")
	for x in [-.334,.334]:
		disk(Vector3(x,1.135,-.458),.052,.017,BRASS,true)
		disk(Vector3(x,1.135,-.441),.038,.018,"121523",true)

func _pinball() -> void:
	for x in [-.35,.35]:
		for z in [-.55,.55]:
			box(Vector3(x,.382,z),.067,.725,.077,"92a3b0")
			disk(Vector3(x,.035,z),.064,.061,EDGE)
	box(Vector3(0,.793,-.026),.872,.336,1.389,EDGE)
	_coin_panel(.668)
	box(Vector3(0,1.391,-.594),.947,.861,.224,EDGE)
	_harbor()
	for x in [-.437,.437]:
		_part("disk",Vector3(x,.884,.508),Vector3(.047,.041,.047),RED,Vector3(0,0,PI*.5))
		box(Vector3(x,.989,0),.043,.065,1.416,"c5d5d8")
		for i in 3:
			box(Vector3(x,.811,-.35+.15*i),.013,.234,.069,[MINT,PINK,BRASS][i],Vector3(.43,0,0))
		box(Vector3(x,1.485,-.47),.021,.628,.019,MINT)
	_playfield()

func _coin_panel(front:float) -> void:
	var chrome:="c5d5d8"
	box(Vector3(0,.777,front),.356,.264,.027,chrome)
	box(Vector3(0,.777,front+.018),.332,.241,.023,DARK)
	for side in [-1.,1.]:
		var x:float=side*.077
		box(Vector3(x,.819,front+.033),.073,.096,.014,chrome)
		box(Vector3(x,.819,front+.042),.059,.082,.01,RED)
		box(Vector3(x,.823,front+.049),.011,.051,.005,DARK)
		box(Vector3(x,.716,front+.032),.077,.053,.014,chrome)
		box(Vector3(x,.716,front+.041),.061,.038,.008,"101522")
		for y in [.676,.879]:disk(Vector3(side*.146,y,front+.03),.006,.005,chrome,true)
	disk(Vector3(0,.792,front+.032),.018,.009,BRASS,true)
	box(Vector3(0,.792,front+.037),.004,.019,.003,DARK)
	var pull:=Vector3(.336,.834,front)
	disk(pull,.056,.023,chrome,true)
	disk(pull+Vector3.BACK*.026,.017,.054,DARK,true)
	disk(pull+Vector3.BACK*.061,.042,.032,BRASS,true)
	disk(pull+Vector3.BACK*.078,.029,.005,RED,true)

func _playfield() -> void:
	const Pin=preload("res://scripts/parlor_pinball.gd")
	box(Vector3(0,.962,0),.817,.012,1.304,"144455")
	box(Vector3(.335,.979,.184),.016,.021,.873,MINT)
	for i in 3:
		var color:String=[MINT,"ffcb61","ff6d6e"][i]
		var p:=Vector3(-.026+.00156*(Pin.LIGHTS[i].x-612.),.997,.014+.00204*(Pin.LIGHTS[i].y-311.))
		disk(p,.083,.055,color)
		disk(p+Vector3.UP*.03,.065,.009,DARK)
		letters(p+Vector3.UP*.037,"BAY"[i],.071,IVORY,false,-PI*.5)
		for x in Pin.BANK_X:
			var tab:=Vector3(-.026+(x-612.)*.00156,.98,.014+(Pin.BANK_Y[i]-311.)*.00204)
			box(tab,.037,.024,.083,DARK)
			box(tab+Vector3.UP*.015,.03,.012,.072,color)
			letters(tab+Vector3.UP*.023,str(i+1),.028,DARK,false,-PI*.5)
		for side in [-1.,1.]:
			var x:float=side*(.107+i*.041)
			box(Vector3(x,.97,.23-.039*i),.04,.003,.011,"5ca5ab",Vector3(0,side*.43,0))
	letters(Vector3(-.023,.97,.226),"+300",.043,MINT,false,-PI*.5)
	for side in [-1.,1.]:
		box(Vector3(-.026+side*.07,.981,-.348),.012,.027,.068,BRASS)
		box(Vector3(side*.132,.996,.479),.212,.036,.048,BRASS,Vector3(0,side*.39,0))
		box(Vector3(side*.285,.987,.351),.165,.026,.029,PINK,Vector3(0,side*.66,0))
	_part("ball",Vector3(.378,.993,.506),Vector3.ONE*.026,"d3fbff")

func place(parent:Node3D,point:Vector3,key:String,relief:Relief=null,snapshot:=false) -> MeshInstance3D:
	if not meshes.has(key):
		_start()
		match key:
			"pool-table":_pool()
			"dart-board":_darts()
			"pinball":_pinball()
		var shell:=_finish(key)
		if not snapshot:
			cabinet_material=Finish.bind_pages(cabinet_material,relief)
			shell.surface_set_material(0,cabinet_material)
	var model:=MeshInstance3D.new()
	model.mesh=meshes[key]
	model.name=key
	model.position=point
	model.set_meta("top",SIZES[key][2])
	parent.add_child(model)
	return model
