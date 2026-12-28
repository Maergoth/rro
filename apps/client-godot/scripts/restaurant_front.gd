extends "res://scripts/scenery.gd"
## Fit the building around its actual service entrance. Every wall and every
## table uses the same frame. Even on legacy plots, eye height stays 1:1.
const Parking=preload("res://scripts/public_parking.gd")
const Exterior=preload("res://scripts/exterior_art.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const CREAM_TRIM:="ffeed1"
const INK_TRIM:="263546"
const BRASS:String="dbab5d"+Tag.METAL
var shell:Node3D
var canopy:Node3D
var entrance:Vector2
var placement:Transform3D
var bounds:Rect2
var leaf:Node3D

static func plan(p:Dictionary) -> Dictionary:
	# The surveyed city supplies a real, full-size pad in this frontage's
	# local coordinates. Legacy streets still fit their reserved envelope.
	var area:Rect2=p.get("cityEnvelope",Parking.envelope(p))
	var dims:=Vector2(p.buildWidth,p.buildHeight)*.5
	var e:Dictionary=p.get("entrance",{})
	var face:String=e.get("edge","north")
	var point:=Vector3(float(e.get("x",2.5))*.5,0.,float(e.get("y",.5))*.5)
	var yaw:=0.
	match face:
		"west":
			yaw=-PI*.5
			point.x=0.
		"east":
			yaw=PI*.5
			point.x=dims.x
		"south":
			yaw=PI
			point.z=dims.y
		_:point.z=0.
	var size_in_street:=Vector2(dims.y,dims.x) if face in ["east","west"] else dims
	var ratio:=minf(1.,minf(area.size.x/size_in_street.x,area.size.y/size_in_street.y))
	var size:=size_in_street*ratio
	var side:=float(p.facing)
	var mid:=Vector2(area.get_center().x,p.z+side*(3.38-size.y*.5))
	var turn:=Basis(Vector3.UP,yaw+(PI if side>0. else 0.)).scaled(Vector3(ratio,1.,ratio))
	var frame:=Transform3D(turn,Vector3(mid.x,.024,mid.y)-turn*Vector3(dims.x*.5,0.,dims.y*.5))
	var handle:=frame*point
	return {"frame":frame,"bounds":Rect2(mid-size*.5,size),"door":Vector2(handle.x,handle.z)}

func build_shop(block,p:Dictionary) -> void:
	set_process(false)
	_paint=block._paint
	var geometry:=plan(p)
	bounds=geometry.bounds
	placement=geometry.frame
	entrance=geometry.door
	block.solids.append(bounds)
	var span:=bounds.size
	var side:=float(p.facing)
	var x:=bounds.get_center().x
	var z:=entrance.y
	var d:=entrance.x
	var outer:Dictionary=p.get("exterior",{})
	var paint:String=block.PAINT[int(p.style)%block.PAINT.size()]
	var trim:String=block.SIGN[int(p.style)%block.SIGN.size()]
	if outer:
		paint=Exterior.swatch(outer.get("wallColorId","cream")).to_html(false)
		trim=Exterior.swatch(outer.get("roof",{}).get("colorId","slate")).to_html(false)
		var yard:=Exterior.new()
		yard.surface=_paint
		add_child(yard)
		yard.setup(p.merged({"street":true,"yard_only":true}))
		var scale_x:float=side*minf(1.,span.x/12.)
		yard.transform=Transform3D(Basis.from_scale(Vector3(scale_x,1.,side*.8)),Vector3(d-scale_x*6.,0,z))
		for item in outer.get("objects",[]):
			if not yard.visible_prop(item):continue
			var pos:Vector3=yard.transform*yard.placed_prop(item).origin
			block.solids.append(Rect2(pos.x-.26,pos.z-.19,.52,.38))
	else:paint=block.wall_coat(int(p.style)%block.PAINT.size(),paint)
	if p.has("cityEnvelope") and p.get("isNpc",false) and not outer:
		_entry_garden(block,p,trim)
	var canvas:String=trim+Tag.FABRIC
	trim+=Tag.METAL
	# The distance shell recedes as one batch. The cornice, canopy, entry,
	# light fittings and painted fascia remain in place over the real walls.
	shell=Node3D.new()
	shell.name="DistanceShell"
	add_child(shell)
	_box(x,1.33,bounds.get_center().y,span.x,2.66,span.y,paint)
	for i in maxi(2,floori(span.x/2.65)):
		var bay:=span.x/maxi(2,floori(span.x/2.65))
		var wx:=bounds.position.x+bay*(i+.5)
		if absf(wx-d)<bay*.5+.65:continue
		_box(wx,1.49,z+side*.03,bay-.33,1.58,.095,trim)
		_box(wx,1.49,z+side*.082,bay-.45,1.45,.025,"ffda81"+Tag.LAMP if p.lit else "40606c"+Tag.CLEAR)
		_box(wx,1.49,z+side*.10,.05,1.46,.04,trim)
		_box(wx,1.93,z+side*.10,bay-.43,.05,.04,trim)
		_box(wx,.69,z+side*.12,bay-.24,.08,.26,CREAM_TRIM)
	_bake(shell)
	# Keep the upper batch independent of the hinged entrance. A service
	# camera can rise above this roof while the shared street stays live.
	canopy=Node3D.new()
	canopy.name="RestaurantCanopy"
	add_child(canopy)
	_box(x,2.87,bounds.get_center().y,span.x+.15,.48,span.y+.18,paint)
	_box(x,3.19,bounds.get_center().y,span.x+.39,.22,span.y+.39,INK_TRIM)
	_box(x,2.996,z+side*.134,span.x+.08,.69,.29,trim)
	for y in [2.692,3.288]:_box(x,y,z+side*.286,span.x+.14,.042,.044,BRASS)
	for sx in [bounds.position.x,bounds.end.x]:
		_box(sx,1.36,z,.19,2.72,.25,trim)
		_box(sx,.23,z,.31,.46,.36,INK_TRIM+Tag.METAL)
		_box(sx,2.46,z,.28,.17,.31,BRASS)
	var stripes:=ceili(span.x/.39)
	for i in stripes:
		var w:=span.x/stripes
		var px:=bounds.position.x+(i+.5)*w
		var tone:String=canvas if i%2==0 else CREAM_TRIM+Tag.FABRIC
		var axes:=Basis(Vector3.RIGHT,side*.23)*Basis.from_scale(Vector3(w+.003,.075,1.14))
		_boxes.append([Transform3D(axes,Vector3(px,2.56,z+side*.54)),tone])
		_box(px,2.348,z+side*1.087,w+.003,.187,.078,tone)
	_box(d,.034,z+side*.30,1.25,.066,.63,INK_TRIM+Tag.PAVING)
	for s in [-1.,1.]:
		_box(d+s*.573,1.16,z+side*.1,.105,2.31,.156,trim)
		_box(d+s*.573,1.93,z+side*.24,.097,.30,.12,"ffda81"+Tag.LAMP)
		_box(d+s*.573,2.11,z+side*.24,.159,.078,.167,BRASS)
	_bake(canopy)
	var label:=Label3D.new()
	label.font=UI.font(810,true)
	label.font_size=80
	label.pixel_size=minf(.0063,(span.x-.68)/maxf(1.,label.font.get_string_size(p.name,HORIZONTAL_ALIGNMENT_LEFT,-1,80).x))
	label.text=p.name
	label.modulate=Color(CREAM_TRIM)
	label.outline_size=6
	label.outline_modulate=Color(INK_TRIM)
	label.position=Vector3(x,2.995,z+side*.31)
	label.rotation.y=PI if side<0. else 0.
	label.visibility_range_end=95.
	canopy.add_child(label)
	build_leaf(d,z,side,trim)

# Use only the shallow strip beneath the original awning. The surveyed
# public walk is two metres out, and both sides of the door must stay clear.
# An owner's commercial plan supplies its own planting instead.
func _entry_garden(block,p:Dictionary,trim:String) -> void:
	const Grove=preload("res://scripts/street_grove.gd")
	const STONE:String="d6c1a0"+Tag.PAVING
	const SOIL:String="59443b"+Tag.GRAVEL
	var side:=float(p.facing)
	var z:=entrance.y+.52*side
	var metal:String=trim+Tag.METAL
	for flank:float in [-1.,1.]:
		var room:=absf(entrance.x-(bounds.position.x if flank<0. else bounds.end.x))-1.58
		if room<.95:continue
		var span:=minf(room,2.42)
		var center:=entrance.x+flank*(1.34+span*.5)
		var base:=Rect2(center-span*.5,z-.35,span,.7)
		block.solids.append(base)
		block._box(center,.053,z,span-.12,.104,.56,metal)
		block._box(center,.238,z,span-.035,.31,.65,STONE)
		block._box(center,.382,z,span,.08,.7,metal)
		block._box(center,.423,z,span-.025,.018,.68,BRASS)
		block._box(center,.431,z,span-.096,.038,.59,SOIL)
		for end:float in [-1.,1.]:
			var at:=center+end*(span*.5-.11)
			block._box(at,.218,z,.047,.30,.66,metal)
			block._box(at,.257,z+side*.334,.024,.024,.013,BRASS)
		var n:=ceili(span/.36)
		for i in n:
			var u:=(float(i)+.5)/n
			var shrub:=Vector3(center+span*(u-.5),.503,z+.066*sin(5.*i))
			var shade:String=["4d713c","75953d","3b6848"][(int(p.style)+i)%3]
			Grove.spray(block,shrub,Vector3(.63,.48+.18*sin(PI*u),.65),u*PI,shade)
			Grove.spray(block,shrub+Vector3(0,.036,side*.219),Vector3(.32,.23,.38),u*6.5,"96ad53")
		# A narrow standard tree defines the corner away from the lettering.
		if room>span+1.5:
			var x:=entrance.x+flank*(room+.91)
			block._box(x,.255,z,.78,.51,.78,STONE)
			block._box(x,.505,z,.82,.074,.82,metal)
			block._box(x,.541,z,.72,.021,.72,SOIL)
			block.solids.append(Rect2(x-.41,z-.41,.82,.82))
			Grove.tree(block,x,z,.7,p.get("regionId",""),.55,Vector2(flank*.6,side))

func build_leaf(d:float,z:float,side:float,trim:String) -> void:
	trim=trim.left(6)+Tag.METAL
	if not _paint:
		_paint=ShaderMaterial.new()
		_paint.shader=preload("res://scripts/streetscape.gdshader")
	leaf=Node3D.new()
	leaf.position=Vector3(d-.51*side,0,z+.147*side)
	add_child(leaf)
	for dx in [.045,.977]:_box(dx*side,1.12,0,.086,2.21,.059,trim)
	for y in [.20,1.87,2.18]:_box(.51*side,y,0,1.,.065 if y>1. else .39,.068,trim)
	_box(.85*side,1.07,.078*side,.038,.44,.05,BRASS)
	for y in [.87,1.27]:_box(.85*side,y,.046*side,.048,.033,.084,BRASS)
	_bake(leaf)

func reveal(on:bool) -> void:
	shell.visible=not on
	if not on:leaf.rotation.y=0.
