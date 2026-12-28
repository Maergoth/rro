extends Node3D
## The north entrance faces the curb. Walking south, A is on the left.
## The directory, guidance, collision and displays all use these same bays.
const Tag=preload("res://scripts/outdoor_surfaces.gd").Tag
const UI=preload("res://scripts/atlas_ui.gd")
const ArtImport=preload("res://runtime3d/look_render.gd").ArtImport
const Art=preload("res://scripts/vehicle_art.gd")
const DARK="142e40"
const AQUA="32cdc1"
const GOLD="ffb45b"
const MILK="fff4dc"
const TARMAC="324459"+Tag.ASPHALT
const LAMP="ffda81"+Tag.LAMP
const STEP:=4.08
const LOT_DEPTH:=27.
const POST_X:=6.14
# Vehicle center tolerance, measured from the centerline of the front
# street. The server checks the same bounds against the last driver report.
const REPAIR_Z:=28.5
const REPAIR_TOLERANCE:=Vector2(1.5,1.25)
const REPAIR_ANGLE:=.35
var service_sign:Label3D
var origin:Vector2
var bodies:Dictionary={}
var tags:Dictionary={}
var bounds:Dictionary={}
var built:Dictionary={}
var pending_bay:=-1
var pending_trim:=-1
var task:=-1
var parsed:ArtImport

func _exit_tree() -> void:
	if task>=0:
		WorkerThreadPool.wait_for_task_completion(task)
		task=-1
		parsed=null

func prepare(i:int,stock:Dictionary,index:int) -> void:
	pending_bay=i
	pending_trim=index
	parsed=ArtImport.new(Art.path(stock.code,index))
	task=WorkerThreadPool.add_task(parsed.parse,false,"Showroom exterior")

func ready_bay() -> int:
	if task<0 or not WorkerThreadPool.is_task_completed(task):return -1
	WorkerThreadPool.wait_for_task_completion(task)
	task=-1
	return pending_bay

static func number(i:int) -> String:
	return ("A" if i<6 else "B")+str(i%6+1)

static func side(i:int) -> float:
	return 1. if i<6 else -1.

static func location(i:int) -> Vector2:
	return Vector2(side(i)*7.42,9.32+(i%6)*STEP)

static func angle(i:int) -> float:
	return side(i)*PI*.5

static func label_3d(host:Node3D,at:Vector3,heading:float,value:String,tint:String,height:float,width:float) -> Label3D:
	var title:=Label3D.new()
	title.position=at
	title.rotation.y=heading
	title.text=value
	title.font=UI.font(850)
	title.font_size=72
	title.outline_size=0
	title.modulate=Color(tint)
	title.pixel_size=minf(height/72.,width/maxf(1.,title.font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,72).x))
	title.visibility_range_end=58.
	title.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(title)
	return title

static func frontage(block,x:float,z:float,branch:="Motor Row") -> void:
	for s:float in [-1.,1.]:
		var a:=x+s*POST_X
		block._box(a,1.965,z,.26,3.93,.37,DARK)
		block._box(a,1.82,z-.195,.084,3.42,.024,AQUA if s>0 else GOLD)
		block._box(a,.26,z,.49,.52,.59,"728592")
	block._box(x,4.02,z,12.91,1.06,.56,DARK)
	block._box(x,4.55,z,13.01,.085,.63,AQUA)
	block._box(x,3.51,z,12.89,.035,.58,LAMP)
	for n in 3:
		block._box(x+4.27-n*.35,4.02,z-.305,.20,.56,.04,AQUA if n!=1 else MILK,.45)
		block._box(x-4.27+n*.35,4.02,z-.306,.20,.56,.04,GOLD if n!=1 else MILK,.45)
	label_3d(block,Vector3(x,4.04,z-.301),PI,branch.to_upper(),MILK,.82,6.14)

func build(block,base:Vector2,branch:="Motor Row") -> void:
	origin=base
	var x:=base.x
	var z:=base.y
	frontage(block,x,z+6.97,branch)
	block._box(x,.007,z+20.,26.6,.014,LOT_DEPTH,TARMAC)
	block._box(x,.016,z+19.93,7.7,.009,26.82,"465869")
	for n in 6:
		for s:float in [-1.,1.]:
			block._box(x+.22*s,.025,z+8.68+n*2.41,.52,.005,.09,"aec2bb")
	for s:float in [-1.,1.]:
		var tone:=AQUA if s>0 else GOLD
		var edge:=x+POST_X*s
		block.solids.append(Rect2(edge-.245,z+6.675,.49,.59))
		# The colour on each canopy follows the aisle and the lot plan.
		block._box(x+3.87*s,.022,z+20.,.09,.009,25.92,tone)
		block._box(x+7.86*s,3.26,z+19.64,7.46,.19,25.19,DARK)
		block._box(x+7.86*s,3.37,z+19.64,7.56,.055,25.27,"a1b4bd")
		block._box(x+4.114*s,3.205,z+19.64,.064,.223,25.19,tone)
		block._box(x+7.86*s,3.22,z+7.032,7.51,.226,.078,tone)
		block._box(x+11.31*s,.19,z+19.64,.35,.38,25.19,DARK)
		block.solids.append(Rect2(x+11.31*s-.18,z+7.03,.36,25.19))
		for j in 7:
			var line:=z+9.32+(j-.5)*STEP
			block._box(x+11.31*s,1.68,line,.24,3.32,.21,"87969c")
			block._box(x+7.58*s,.029,line,6.93,.016,.08,MILK)
			block._box(x+7.91*s,3.09,line,7.24,.14,.12,"385369")
		for n in 4:
			var p:=x+12.43*s
			var row:=z+8.95+n*6.97
			block._box(p,.296,row,1.43,.59,1.48,"b9ad91")
			block._box(p,.591,row,1.28,.031,1.33,"493738")
			block._crown(p,.99,row,1.54,1.16,1.5,"417b54")
			block._crown(p-.205,1.32,row+.18,.98,.92,.92,"669351")
			block.solids.append(Rect2(p-.72,row-.74,1.44,1.48))
	for i in 12:
		var stall:=base+location(i)
		var s:=side(i)
		var tone:=AQUA if s>0 else GOLD
		var a:=stall.x
		var d:=stall.y
		block._box(a,.021,d,6.25,.012,3.84,"293841")
		block._box(a+s*2.53,.107,d,.315,.19,1.81,"e4b35a")
		block._box(a,3.139,d,3.53,.047,.127,LAMP)
		block._box(a-2.63*s,3.139,d,.085,.047,2.76,LAMP)
		# Suspended double-sided bay board, clear of driver head height.
		var p:=a-s*3.08
		block._box(p,2.772,d,.099,.655,2.95,DARK)
		block._box(p,2.44,d,.108,.04,2.95,tone)
		block._box(p,2.776,d-s*1.019,.117,.57,.76,"10222f")
		var rot:=-s*PI*.5
		label_3d(self,Vector3(p-.068*s,2.78,d-s*1.019),rot,number(i),tone,.442,.69)
		tags[i]=label_3d(self,Vector3(p-.067*s,2.78,d+s*.391),rot,"",MILK,.281,1.959)
		# Visible from the street through the open end of each bay.
		label_3d(self,Vector3(p+.065*s,2.78,d),-rot,number(i),tone,.44,1.)
		bounds[i]=Rect2(stall-Vector2(2.6,1.34),Vector2(5.2,2.68))
	# Slatted end wall with a second marquee facing the back street.
	block._box(x,1.256,z+33.12,21.74,2.512,.22,DARK)
	block.solids.append(Rect2(x-10.87,z+33.01,21.74,.22))
	for n in 14:
		block._box(x, .12+n*.165,z+32.988,21.72,.093,.056,"765443")
	block._box(x,2.52,z+33.12,21.9,.07,.32,LAMP)
	label_3d(self,Vector3(x,1.53,z+33.246),0.,branch.to_upper(),MILK,.78,6.)
	repair_garage(block,x,z)

# Span the two display canopies. Leave the sidewalks alongside the lift
# open for people walking up to A5–6 and B5–6. Everything except the two
# signs bakes into the same block batch as the showroom.
func repair_garage(block,x:float,z:float) -> void:
	var front:=z+23.6
	var rear:=z+33.
	var track:=z+REPAIR_Z
	var steel:="263c46"+Tag.METAL
	var enamel:="bf6043"+Tag.ENAMEL
	block._box(x,3.26,front+4.81,8.26,.19,9.65,steel)
	block._box(x,3.37,front+4.81,8.16,.055,9.65,"a1b4bd")
	block._box(x,2.82,rear+.12,8.16,.6,.22,steel)
	block._box(x,3.22,front,9.37,1.09,.39,DARK)
	block._box(x,3.79,front,9.46,.095,.51,AQUA)
	block._box(x,2.68,front,9.35,.065,.46,GOLD)
	label_3d(self,Vector3(x,3.23,front-.208),PI,"REPAIRS",MILK,.82,4.4)
	block._box(x,1.54,rear-.09,4.45,1.22,.15,steel)
	block._box(x,1.54,rear-.18,4.24,.99,.038,"0c2333")
	service_sign=label_3d(self,Vector3(x,1.54,rear-.21),PI,"DRIVE IN",AQUA,.51,3.99)
	# Recessed alignment deck with painted approach arrows and low runways.
	block._box(x,.026,track,5.86,.01,7.42,"545d67"+Tag.ASPHALT)
	block._box(x,.034,track,3.16,.009,7.22,steel)
	for j in 4:
		block._box(x,3.076,front+1.05+j*2.35,8.13,.16,.14,"405066"+Tag.METAL)
	for s:float in [-1.,1.]:
		var post:=x+4.52*s
		block._box(post,1.36,front,.23,2.72,.26,steel)
		block._box(post,.48,front,.32,.96,.34,GOLD)
		block.solids.append(Rect2(post-.16,front-.17,.32,.34))
		for i in 3:
			block._box(post,.21+.28*i,front,.325,.103,.345,steel)
			block._box(x+s*(2.95+.37*i),3.22,front-.215,.175,.62,.056,GOLD if i!=1 else MILK,s*.44)
			var stripe:=Basis(Vector3.UP,s*.52)*Basis.from_scale(Vector3(1.06,.01,.15))
			block._boxes.append([Transform3D(stripe,Vector3(x+.45*s,.031,front-2.35+i*.74)),GOLD])
		var side_wall:=x+s*3.78
		block._box(side_wall,1.59,rear-1.12,.18,3.18,2.24,steel)
		block.solids.append(Rect2(side_wall-.09,rear-2.24,.18,2.24))
		block._box(side_wall-s*.104,1.59,rear-1.12,.034,1.26,2.15,"a1b4bd")
		block._box(side_wall-s*.124,1.09,rear-1.12,.014,.148,2.15,enamel)
		block._box(x+s*2.27,2.97,track,.26,.09,7.83,steel)
		block._box(x+s*2.27,2.913,track,.15,.04,7.62,LAMP)
		block._box(x+s*1.5,.044,track,.119,.013,7.14,GOLD)
		block._box(x+s*.92,.047,track,.57,.02,6.53,"405066"+Tag.METAL)
		for i in 6:
			block._box(x+s*.92,.06,track+(i-2.5)*1.2,.5,.012,.05,"87969c")
		# Fitted rear tool drawers, handles and a high task light.
		var cabinet:=x+s*2.96
		block._box(cabinet,.52,rear-.2,1.37,1.04,.43,steel)
		block._box(cabinet,1.044,rear-.2,1.42,.068,.49,"a1b4bd")
		block.solids.append(Rect2(cabinet-.71,rear-.445,1.42,.49))
		for i in 4:
			block._box(cabinet,.21+i*.226,rear-.424,1.27,.205,.059,enamel)
			block._box(cabinet,.264+i*.226,rear-.477,.72,.034,.049,MILK)
		block._box(cabinet,2.2,rear-.24,1.38,.087,.32,steel)
		block._box(cabinet,2.146,rear-.24,1.18,.037,.142,LAMP)

func in_bay(p:Vector2,angle:float) -> bool:
	var delta:=(p-origin-Vector2(0.,REPAIR_Z)).abs()
	return delta.x<=REPAIR_TOLERANCE.x and delta.y<=REPAIR_TOLERANCE.y and absf(sin(angle))<=REPAIR_ANGLE

func guide_driver(p:Vector2,angle:float,driving:bool,stopped:bool) -> void:
	var local:=p-origin
	var caption:="DRIVE IN"
	if driving and absf(local.x)<4. and local.y>14. and local.y<33.:
		if absf(local.x)>REPAIR_TOLERANCE.x or absf(sin(angle))>REPAIR_ANGLE:caption="LINE UP"
		elif local.y>REPAIR_Z+REPAIR_TOLERANCE.y:caption="BACK UP"
		elif local.y>=REPAIR_Z-REPAIR_TOLERANCE.y:caption="READY" if stopped else "STOP"
		else:caption="SLOW"
	if service_sign.text==caption:return
	service_sign.text=caption
	service_sign.modulate=Color(AQUA if caption in ["READY","DRIVE IN"] else GOLD)

func contains(p:Vector2) -> bool:
	# Include the near sidewalk. The automatic parking step lands at 4.97 m.
	return Rect2(origin+Vector2(-13.57,4.),Vector2(27.14,30.4)).has_point(p)

func blocked(p:Vector2,radius:float) -> bool:
	for box:Rect2 in bounds.values():
		if box.grow(radius).has_point(p):return true
	return false

func reach(p:Vector2,forward:Vector2) -> int:
	var best:=-1
	var weight:=-INF
	for i:int in bounds:
		var rect:Rect2=bounds[i]
		var to:=p.clamp(rect.position,rect.end)-p
		var gap:=to.length()
		var facing:=forward.dot(to.normalized())
		if gap>2.5 or facing<.32:continue
		var score:=facing*2.-gap
		if score>weight:
			best=i
			weight=score
	return best

func display(renderer,stock:Dictionary,index:int,i:int,day:float,paint_seed:=0) -> void:
	if built.get(i)==index and bodies[i].get_meta("paint_seed",0)==paint_seed:return
	var variant:Dictionary=stock.variants[index]
	var model:=Art.instance(renderer,stock.code,index,parsed if task<0 else null,paint_seed)
	for mat in renderer.contours:
		mat.set_shader_parameter("outdoor_tint",Color("cdd9e1").lerp(Color.WHITE,day))
	renderer.contours.clear()
	var p:=origin+location(i)
	model.position=Vector3(p.x,.034,p.y)
	model.rotation.y=angle(i)+PI*.5
	var size:=Vector2(variant.size[0],variant.size[1])
	bounds[i]=Rect2(p-size*.5,size)
	if bodies.has(i):bodies[i].free()
	bodies[i]=model
	built[i]=index
	add_child(model)
	Art.contact(model,size,.002)
