extends Node3D
## Local visits, never commuters, can be a neighbour's cat or dog. Keep the
## same coat on the round trip, through page eviction and on other clients.
const NAMES:=["Ginger tabby","Tuxedo cat","Siamese cat","Shiba","Beagle","Sheepdog"]
const COATS:=["d27b39","333143","dfc9ac","b96332","e8dbbf","404051"]
const MARKS:=["853d28","222134","503739","97452b","864126","262b38"]
const CREAM:="fff1d5"
const INK:="231e2a"
const UNSET:=-1
var kind:int
const Radiance=preload("res://scripts/street_radiance.gd")
const Groom=preload("res://scripts/street_groom.gd")
var fur:=Groom.new()
var head:MeshInstance3D
var tail:MeshInstance3D
var eyes:MeshInstance3D
var ears:Array[MeshInstance3D]=[]
var age:=0.
var cycle:=0.
var feet:Array[MeshInstance3D]=[]
var trunk:MeshInstance3D
static var pieces:={}

static func variety(id:String) -> int:
	if not id.ends_with("/visit"):return UNSET
	var roll:=hash("porch/"+id)
	# About one in thirty local errands. Use different bits for the coat.
	return (roll>>8)%6 if roll%31==0 else UNSET

# Coloured ellipsoids and tapered ears. One cached surface per
# moving part, shared by every instance with this coat. Sizes are radii.
# Worker side. Only plain data crosses back to the street. Each shape is
# sampled once per coat, including the same paw used for all four feet.
static func bake(parts:Array) -> Array:
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var colors:=PackedColorArray()
	var indices:=PackedInt32Array()
	for spec:Array in parts:
		var at:Vector3=spec[0]
		var radii:Vector3=spec[1]
		var tint:=Color(spec[2]).srgb_to_linear()
		var tilt:=Basis(Vector3.FORWARD,spec[3]) if spec.size()>3 else Basis.IDENTITY
		var base:=vertices.size()
		# Spend the extra rings on the profile seen at arm's length.
		var sides:=24 if radii.length()>.14 else 16 if radii.length()>.044 else 10
		var bands:=maxi(6,sides>>1)
		for ring in bands+1:
			var angle:=(float(ring)/bands-.5)*PI
			var taper:=1.-.8*maxf(0.,sin(angle)) if spec.size()>4 else 1.
			for i in sides:
				var dir:=Vector3(cos(i*TAU/sides)*cos(angle),sin(angle),sin(i*TAU/sides)*cos(angle))
				var p:=dir*Vector3(taper,1.,taper)
				vertices.append(at+tilt*(p*radii))
				normals.append(tilt*(dir/radii).normalized())
				colors.append(tint)
				if not ring:continue
				var a:=base+(ring-1)*sides+i
				var b:=base+(ring-1)*sides+(i+1)%sides
				if ring>1:indices.append_array([a,b,a+sides])
				if ring<bands:indices.append_array([b,b+sides,a+sides])
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_INDEX]=indices
	return arrays

static func install(key:String,arrays:Array) -> void:
	if pieces.has(key):return
	if key.get_slice("/",1) in ["head","body","leg","tail","ear0","ear1"]:Groom.sources[key]=arrays
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var coat:=StandardMaterial3D.new()
	coat.vertex_color_use_as_albedo=true
	coat.roughness=.16 if key.ends_with("/eyes") else .86
	mesh.surface_set_material(0,coat)
	pieces[key]=mesh

static func form(key:String,parts:Array=[]) -> MeshInstance3D:
	var unit:=MeshInstance3D.new()
	# The street sun and its shadow map use a dedicated layer. Include
	# the stroking hand and birds, which use this same mesh builder.
	unit.layers|=Radiance.LAYER
	if not pieces.has(key):install(key,bake(parts))
	unit.mesh=pieces[key]
	return unit

static func prepared(index:int) -> bool:
	var prefix:=str(index)+"/"
	for part in ["body","head","tail","ear0","ear1","eyes","leg"]:
		if not pieces.has(prefix+part):return false
	return true

static func cut(index:int,out:Dictionary) -> void:
	var dog:=index>=3
	var coat:String=COATS[index]
	var dark:String=MARKS[index]
	var patch:String=dark if index==2 else CREAM
	var prefix:=str(index)+"/"
	var body:=[[Vector3.ZERO,Vector3(.122,.137,.284),coat],
		[Vector3(0.,.046,.195),Vector3(.11,.148,.103),coat],
		[Vector3(0.,.004,.243),Vector3(.091,.13,.071),patch],
		[Vector3(0.,.117,.215),Vector3(.119,.029,.115),"138982" if dog else "c5453c"],
		[Vector3(0.,.091,.325),Vector3(.025,.026,.009),"f3b648"]]
	# The shoulder ruff, rear haunches and bib carry the silhouette
	# even before the close coat has streamed in.
	for side in [-1.,1.]:
		var s:=float(side)
		var haunch:=.071 if dog else .062
		body.append([Vector3(s*.072,.003,-.144),Vector3(haunch,.115,.109),coat])
		if dog:
			body.append([Vector3(s*.066,.031,.148),Vector3(.068,.123,.096),coat,-s*.15])
		if index==5:
			body.append([Vector3(s*.068,.056,.21),Vector3(.096,.146,.114),CREAM,-s*.26,true])
		elif index in [1,3]:
			body.append([Vector3(s*.034,-.012,.239),Vector3(.044,.115,.085),patch,s*.32,true])
	if index==4:body.append([Vector3(0.,.028,-.05),Vector3(.125,.123,.181),INK])
	if index==0:
		for z in [-.14,-.045,.06]:body.append([Vector3(0.,.044,z),Vector3(.124,.105,.024),dark])
	out[prefix+"body"]=bake(body)
	var muzzle:=.162 if dog else .117
	var face:=[[Vector3.ZERO,Vector3(.139,.131,.131),dark if index==4 else coat],
		[Vector3(0.,-.041,muzzle),Vector3(.083,.057,.076 if dog else .032),patch],
		[Vector3(0.,-.022,muzzle+(.066 if dog else .028)),Vector3(.031,.02,.017),INK if dog else "bb7674"]]
	if index in [1,4,5]:face.append([Vector3(0.,.023,.109),Vector3(.028,.088,.026),CREAM])
	# Frame the eyes with the darker outer iris and keep both
	# highlights on the same side. The muzzle curves away at the chin.
	var gaze:=[]
	var nose:=muzzle+(.066 if dog else .028)
	var iris:String=["91b776","ddb355","76cbe3","854629","915233","8b6544"][index]
	var floppy:=index>=4
	for side in [-1.,1.]:
		var s:=float(side)
		out[prefix+("ear0" if s<0. else "ear1")]=bake([
			[Vector3(s*.025,-.094,.001),Vector3(.052,.134,.078),dark,-s*.12]
		] if floppy else [
			[Vector3(s*.011,.045,-.005),Vector3(.055,.092,.043),dark,.28*s,true],
			[Vector3(s*.011,.044,.015),Vector3(.034,.065,.031),"ce8375",.28*s,true]])
		# The two curved lips meet below the nose. Keep the eyes on
		# a separate pivot so lids close without shrinking the face.
		var lip:=muzzle+(.076 if dog else .032)
		face.append([Vector3(.013*s,-.025,nose+.014),Vector3(.006,.0038,.0027),"0e0b14" if dog else "813d44",s*.34])
		if index in [0,1,3]:
			face.append([Vector3(s*.06,-.046,.097),Vector3(.044,.037,.034),patch,-s*.28])
		if not dog:
			for dot in 3:
				var x:=.029+.014*dot
				var z:=muzzle+.032*sqrt(1.-pow(x/.083,2.)-.007)
				face.append([Vector3(s*x,-.045,z),Vector3.ONE*.0024,dark])
		face.append([Vector3(.016*s,-.054,lip-.003),Vector3(.018,.0027,.004),INK,.1*s])
		face.append([Vector3(.002*s,-.044,lip),Vector3(.0028,.012,.003),INK,.24*s])
		if index==2:face.append([Vector3(s*.052,.009,.087),Vector3(.069,.063,.042),dark])
		gaze.append([Vector3(s*.061,0.,.114),Vector3(.025,.028,.015),INK,s*.18])
		gaze.append([Vector3(s*.061,0.,.119),Vector3(.021,.024,.013),iris,s*.18])
		gaze.append([Vector3(s*.06,.002,.127),Vector3(.015 if dog else .010,.019,.009),"130f1d"])
		gaze.append([Vector3(s*.06-.005,.012,.135),Vector3.ONE*.0053,CREAM])
		gaze.append([Vector3(s*.06+.006,-.008,.134),Vector3.ONE*.0024,"cae6f2"])
		if index==3:face.append([Vector3(s*.062,.057,.104),Vector3(.024,.011,.013),CREAM,-s*.18])
		if not dog:
			for row in 3:
				face.append([Vector3(.11*s,-.04-.013*row,.14),Vector3(.085,.0016,.0018),"eadfca",s*(.12*row-.11)])
			if index==0:
				face.append([Vector3(.027*s,.082,.096),Vector3(.009,.038,.009),dark,s*.3])
				face.append([Vector3(.087*s,.047,.087),Vector3(.01,.026,.012),dark,s*.78])
		if index==5:
			for j in 3:face.append([Vector3(s*(.018+.04*j),.078,.099),Vector3(.046,.06,.051),CREAM if j==0 else dark,s*.36])
	out[prefix+"head"]=bake(face)
	out[prefix+"eyes"]=bake(gaze)
	out[prefix+"leg"]=bake([[Vector3(0.,-.093,0.),Vector3(.043,.124,.052),coat],
		[Vector3(0.,-.19,.004),Vector3(.031,.068,.032),patch],
		[Vector3(0.,-.235,.021),Vector3(.043,.028,.055),patch],
		[Vector3(0.,-.26,.018),Vector3(.026,.005,.028),dark],
		[Vector3(-.018,-.244,.055),Vector3(.019,.018,.024),patch],
		[Vector3(.018,-.244,.055),Vector3(.019,.018,.024),patch]])
	var curl:=index==3
	out[prefix+"tail"]=bake([[Vector3(0.,.098,-.046),Vector3(.042,.137,.049),dark],
		[Vector3(0.,.214,.001 if curl else -.08),Vector3(.05,.089,.077 if curl else .05),coat],
		[Vector3(0.,.227 if curl else .3,.074 if curl else -.082),Vector3(.041,.064,.048),patch]])

func setup(index:int) -> void:
	kind=index
	name=NAMES[kind]
	scale=Vector3.ONE*[.83,.88,.78,1.18,1.,1.47][kind]
	var prefix:=str(kind)+"/"
	trunk=form(prefix+"body")
	add_child(trunk)
	trunk.position.y=.263
	var floppy:=kind>=4
	for side in [-1.,1.]:
		var s:=float(side)
		var ear:=form(prefix+"ear"+str(ears.size()))
		ear.position=Vector3(s*.115,.082,0.) if floppy else Vector3(s*.081,.071,0.)
		ears.append(ear)
		for end in [-1.,1.]:
			var foot:=form(prefix+"leg")
			foot.position=Vector3(s*.077,0.,.161*float(end))
			trunk.add_child(foot)
			feet.append(foot)
	head=form(prefix+"head")
	head.position=Vector3(0.,.184,.249)
	trunk.add_child(head)
	for ear in ears:head.add_child(ear)
	eyes=form(prefix+"eyes")
	eyes.position.y=.012
	head.add_child(eyes)
	tail=form(prefix+"tail")
	tail.position=Vector3(0.,.036,-.217)
	trunk.add_child(tail)

func head_height() -> float:
	return scale.y*(trunk.position.y+head.position.y)

func groom(dt:float,distance:float,touch:float) -> void:
	fur.step(dt,self,distance,touch)

func _exit_tree() -> void:
	fur.cancel()

func walk(dt:float,meters:float,pace:float,touch:float) -> void:
	# One pace per pair of diagonal paws. A corrected network pose
	# should not spin every leg through multiple strides.
	cycle=fposmod(cycle+minf(meters,dt*2.4)/(.61*scale.y),1.)
	age+=dt
	move(cycle,pace,touch)

func move(phase:float,pace:float,touch:float) -> void:
	var stride:=phase*TAU
	var amount:=clampf(pace/1.2,0.,1.)
	var lift:=smoothstep(0.,.35,touch)*(1.-smoothstep(1.2,1.8,touch))
	var breath:=sin(age*3.2+kind)*.003
	trunk.position.y=.263+breath+.011*amount*absf(sin(stride))-.022*lift
	for i in 4:
		var beat:=stride+(0. if i in [0,3] else PI)+(.19 if i%2==0 else 0.)
		var swing:=.57*sin(beat)*amount
		feet[i].rotation.x=swing
		feet[i].position.y=.263*cos(swing)-trunk.position.y+.036*amount*maxf(0.,-cos(beat))
	var blink:=smoothstep(.0,.075,absf(fposmod(age+kind*.57,4.1)-2.3))
	eyes.scale.y=lerpf(.08,1.,blink*(1.-lift*(.76 if kind<3 else .45)))
	for i in 2:
		var flick:=maxf(0.,1.-absf(fposmod(age+i*3.1+kind,5.7)-2.)*4.)
		ears[i].rotation.z=(1. if i==0 else -1.)*(flick*.32+lift*.21)
		ears[i].rotation.x=(.34 if kind>=4 else .075)*amount*sin(stride*2.+i*.5)+lift*.14
	head.rotation=Vector3(-.05-.39*lift+.09*sin(touch*13.)*lift,.065*sin(stride)*amount,.25*lift)
	tail.rotation=Vector3(-.58 if kind>=4 else .12,0.,.16*sin(age*2.1)+.15*amount*sin(stride)+lift*(.83 if kind>=3 else .31)*sin(touch*(19. if kind>=3 else 6.)))
