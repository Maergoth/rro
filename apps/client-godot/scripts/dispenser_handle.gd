extends MultiMeshInstance3D
## One instanced batch for the movable nozzle, retractable line and inlet.
## All coordinates are district-local, including during a window visit.
const Tag=preload("res://scripts/outdoor_surfaces.gd").Tag
const SEGMENTS:=18
const TOOL_PARTS:=15
const PIVOT:=Vector3(.084,0.,.066)
const OPEN_ANGLE:=1.88
const CONTACTS:=[Vector2(0,.019),Vector2(-.019,.006),Vector2(.019,.006),Vector2(-.012,-.016),Vector2(.012,-.016)]
# Preconvert once. The moving line uses the same rubber for all 18 links.
static var rubber:=Color("1a2835"+Tag.RUBBER).srgb_to_linear()
static var steel:=Color("bdcbd2"+Tag.BRUSHED).srgb_to_linear()
static var dark:=Color("4e6274"+Tag.BRUSHED).srgb_to_linear()
static var brass:=Color("edb755"+Tag.BRUSHED).srgb_to_linear()
var accent:Color:
	set(pigment):
		accent=pigment
		grip=Color(pigment,Color("ffffff"+Tag.MOULDING).a).srgb_to_linear()
var grip:Color
var electric:=false
var lane:=0
var side:=0.
var holster:Transform3D
var outlet:Vector3
var socket:Transform3D
var digits:=Label3D.new()
var repeater:=Label3D.new()
var units:="L"
var cursor:=0
var squeezing:=false
var pose:Transform3D
var has_port:=false
var socket_open:=false
var unlatched:=false
var flap_angle:=0.
var hinge:Tween
var returning:Tween
var held_by:=""

func setup(surface:ShaderMaterial,x:float,z:float,flank:float,ev:bool) -> void:
	side=flank
	lane=int(-side if ev else side)
	electric=ev
	if ev:units="kWh"
	accent=Color("35e2ce" if ev else "ffb339")
	var edge:=-1. if ev else 1.
	holster=Transform3D(Basis(Vector3.UP,side*PI*.5),Vector3(x+side*.312,1.283,z+.628*edge))
	outlet=Vector3(x+side*.196,1.805,z+.596*edge)
	var barrel:=CylinderMesh.new()
	barrel.top_radius=.5
	barrel.bottom_radius=.5
	barrel.height=1.
	barrel.radial_segments=12
	barrel.rings=0
	multimesh=MultiMesh.new()
	multimesh.transform_format=MultiMesh.TRANSFORM_3D
	multimesh.mesh=barrel
	multimesh.use_colors=true
	multimesh.instance_count=SEGMENTS+TOOL_PARTS+15
	material_override=surface
	layers|=preload("res://scripts/street_radiance.gd").LAYER
	visibility_range_end=54.
	add_child(digits)
	digits.position=Vector3(x+side*.412,1.587,z)
	digits.rotation.y=side*PI*.5
	digits.font_size=42
	digits.pixel_size=.00138
	digits.modulate=Color("d6fffa")
	digits.outline_size=0
	digits.visibility_range_end=19.
	add_child(repeater)
	repeater.position=Vector3(x-side*.421,1.488,z)
	repeater.rotation.y=-side*PI*.5
	repeater.font_size=44
	repeater.modulate=digits.modulate
	repeater.pixel_size=.00128
	repeater.outline_size=0
	repeater.visibility_range_end=19.
	readout(0.,0,35 if ev else 95)
	move(holster)

func readout(amount:float,cents:int,unit_price:int) -> void:
	var text:="%s   $%.2f/%s\n%.2f %s   $%.2f"%["EV" if electric else "GAS",unit_price*.01,units,amount,units,cents*.01]
	if digits.text!=text:
		digits.text=text
		repeater.text=text

func return_to_hook() -> void:
	if returning: return
	var from:=pose
	returning=create_tween()
	returning.tween_method(func(t:float):move(from.interpolate_with(holster,t)),0.,1.,clampf(from.origin.distance_to(holster.origin)*.16,.19,.92)).set_trans(Tween.TRANS_SINE)
	returning.tween_callback(func():returning=null)

func part(at:Transform3D,a:Vector3,b:Vector3,width:float,tone:Color) -> void:
	var delta:=b-a
	var axes:=Basis(Quaternion(Vector3.UP,delta.normalized()))*Basis.from_scale(Vector3(width,delta.length()+.004,width))
	multimesh.set_instance_transform(cursor,at*Transform3D(axes,(a+b)*.5))
	multimesh.set_instance_color(cursor,tone)
	cursor+=1

func band(at:Transform3D,z:float,depth:float,width:float,tone:Color) -> void:
	part(at,Vector3(0,0,z),Vector3(0,0,z+depth),width,tone)

func port(show_port:bool,at:=Transform3D.IDENTITY,opened:=false) -> void:
	var lift:=show_port and (opened or held_by!="")
	if has_port==show_port and (not show_port or socket.is_equal_approx(at) and socket_open==opened and lift==unlatched):return
	var mounting:=not has_port
	has_port=show_port
	socket_open=opened
	socket=at
	# For an observer socket_open tracks docking, while held_by includes
	# the walk from the pump. The driver sees the flap open on pickup.
	unlatched=lift
	var angle:=OPEN_ANGLE if lift else 0.
	if hinge:hinge.kill()
	hinge=null
	if not show_port or not is_inside_tree() or (mounting and opened):
		flap_angle=angle
	elif not is_equal_approx(angle,flap_angle):
		hinge=create_tween()
		hinge.tween_method(swing,flap_angle,angle,.22).set_trans(Tween.TRANS_SINE)
		hinge.tween_callback(func():hinge=null)
	move(pose,squeezing)

func swing(angle:float) -> void:
	flap_angle=angle
	move(pose,squeezing)

func inlet() -> void:
	band(socket,-.19,.192,.18,dark)
	band(socket,.002,.012,.165,grip)
	band(socket,.014,.015,.134,rubber)
	band(socket,.028,.012,.097 if electric else .079,steel)
	band(socket,.04,.006,.074 if electric else .057,rubber)
	if flap_angle>0.:
		if electric:
			for pin:Vector2 in CONTACTS:
				band(socket.translated_local(Vector3(pin.x,pin.y,0.)),.046,.008,.008,brass)
		else:
			band(socket,.046,.005,.043,steel)
			band(socket,.051,.002,.032,rubber)
	# A fixed knuckle on the jamb. The rubber seal turns with the lid.
	part(socket,PIVOT-Vector3.UP*.038,PIVOT+Vector3.UP*.038,.016,steel)
	part(socket,PIVOT,Vector3(.072,0.,.016),.016,dark)
	var flap:=socket*Transform3D(Basis(Vector3.UP,flap_angle),PIVOT)
	flap=flap.translated_local(Vector3(-PIVOT.x,0.,0.))
	band(flap,-.002,.014,.162,dark)
	band(flap,-.006,.004,.119,rubber)
	band(flap,.012,.004,.123,grip)

func move(at:Transform3D,pressed:=false) -> void:
	cursor=0
	pose=at
	squeezing=pressed
	# A quick click or a late report can dock before the swing finishes.
	if hinge and socket_open and at.is_equal_approx(socket):
		hinge.kill()
		hinge=null
		flap_angle=OPEN_ANGLE
	# The nose slides into the cup. The trigger pivots toward the grip.
	band(at,0.,.128,.062 if electric else .029,rubber if electric else steel)
	band(at,.068,.027,.082 if electric else .052,steel)
	band(at,.106,.042,.101,rubber)
	band(at,.14,.128,.112,grip)
	band(at,.257,.04,.097,dark)
	band(at,.294,.012,.079,rubber)
	part(at,Vector3(0,-.014,.244),Vector3(0,-.207,.289),.075,rubber)
	part(at,Vector3(0,-.018,.15),Vector3(0,-.185,.165),.019,grip)
	part(at,Vector3(0,-.185,.165),Vector3(0,-.199,.292),.024,grip)
	part(at,Vector3(0,-.031,.219),Vector3(0,-.142,.232 if pressed else .185),.023,steel)
	part(at,Vector3(0,-.19,.284),Vector3(0,-.233,.312),.071,dark)
	part(at,Vector3(0,-.233,.312),Vector3(0,-.261,.331),.061,rubber)
	for i in 3:
		var mid:=Vector3(0,-.233,.312).lerp(Vector3(0,-.261,.331),.16+.34*i)
		var axis:=Vector3(0.,-.002,.0014)
		part(at,mid-axis,mid+axis,.074-.004*i,rubber)
	var end:=at*Vector3(0,-.261,.331)
	var slack:=clampf(1.-outlet.distance_to(end)/6.,0.,1.)
	var edge:=-1. if electric else 1.
	var a:=outlet+Vector3(-side*(1.13 if electric else .74),-1.68,.32*edge)*slack
	var b:=end+Vector3(side*.29,-1.14,.14*edge)*slack
	if socket_open and at.origin.distance_squared_to(socket.origin)<.16:
		# Route the slack to the side of someone standing at the port.
		# The same curve works for both banks and a backed-in car.
		var offset:=outlet.z-(socket*Vector3(0,-.261,.331)).z
		var flank:=signf(offset) if absf(offset)>.1 else edge
		var bow:=flank*clampf(.85-.22*absf(offset),.16,.85)*slack
		var attach:=1.-smoothstep(0.,.4,at.origin.distance_to(socket.origin))
		a.z=lerpf(a.z,outlet.z+.62*bow,attach)
		b.z=lerpf(b.z,end.z+1.36*bow,attach)
	var last:=outlet
	for i in range(1,SEGMENTS+1):
		var point:=outlet.bezier_interpolate(a,b,end,float(i)/SEGMENTS)
		point.y=maxf(.24,point.y)
		part(Transform3D.IDENTITY,last,point,.052 if electric else .039,rubber)
		last=point
	if has_port:inlet()
	multimesh.visible_instance_count=cursor
