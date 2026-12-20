extends RefCounted
## Committed home elevations, shared by the garden editor and the streamed lot.
## In these coordinates +Z faces the garden, and the entry sits at (6,0,0).
## The garage occupies its own strip of the lot. Never instantiate a room here.
const Contents=preload("res://scripts/window_furniture.gd")
const Finishes=preload("res://scripts/finish_catalog.gd")
const STOREY:=2.65
# On a 40 m block a house shares half the frontage with its neighbour.
# Put the bay next to the centre line, leaving the cross-street walk clear.
const DOOR:=1.28
const BAY:=7.98
const DRIVE:=BAY-DOOR
const HALF_SPAN:=4.78
# Keep the same parcel edges when swapping the drive to the cross-street
# side. These are offsets from the lot address, not from the front door.
const OUTER_BAY:=DOOR-HALF_SPAN+1.71
const CREAM:=Color("fff3d7")
const INK:=Color("273843")
const BRASS:=Color("dda554")
const BULB:=Color(Color("ffdf99"),0.)
const BASE:={"oak-plank":"b57940","walnut-plank":"704530","terrazzo":"c8b6a7","white-hex":"e4e1dd",
	"slate-tile":"526672","commercial-vinyl":"5d504a","pattern-cement":"728487","sealed-concrete":"7c8482"}
var kit
var width:float
var depth:float
var entry:float
var height:float
var wall:Color
var trim:Color
var cover:Color
var clear_glass:bool
var aperture_count:=0
var glass:SurfaceTool

static func frontage_direction(place:Dictionary) -> float:
	# World +X is street-right when the entrance faces +Z.
	if place.has("residential") or place.has("snapshot"):
		match place.get("exterior",{}).get("garageSide",""):
			"left":return -float(place.facing)
			"right":return float(place.facing)
	return 1. if fposmod(place.x,40.)<20. else -1.

static func entry_offset(place:Dictionary) -> float:
	var inward:=1. if fposmod(place.x,40.)<20. else -1.
	return inward*(DOOR if frontage_direction(place)==inward else OUTER_BAY+DRIVE)

static func parcel_scale(tiles:int,doors:Array=[]) -> float:
	# The centre tile of even plans is a quarter metre off the centreline.
	# Most homes fit at 1:1. Keep the same proportions on larger estates,
	# including glazed openings, furniture, storeys and the roof pitch.
	# A side entrance needs a walkable passage even after moving the garage.
	var passage:bool=doors and (doors[1] or doors[3])
	var span:=DRIVE-1.55-.86 if passage else HALF_SPAN
	return minf(1.,span/(floorf(tiles*.5)*.5+.25))

static func yard_x(tile:float,street:bool) -> float:
	if tile<6.:return 6.+(tile-6.)*(.8 if street else 1.)
	if tile<9.:return 6.+(tile-6.)*(DRIVE-1.71)/3.
	return 6.+DRIVE+(tile-10.5)*1.14

func build(artist,plan:Dictionary,paint:Color,roof:String,tiles:Color) -> void:
	kit=artist
	wall=paint
	trim=paint.darkened(.52)
	cover=tiles
	width=plan.width*.5
	depth=plan.height*.5
	height=STOREY*plan.levels.size()+.12
	entry=floorf(plan.width*.5)*.5+.25
	var doors:Array=plan.get("doors",[])
	var ratio:=parcel_scale(plan.width,doors)
	var direction:float=-1. if kit.address.get("flipPlan",false) else 1.
	var frame:=Transform3D(Basis.from_scale(Vector3(direction,1.,1.)*ratio),Vector3(6.-direction*entry*ratio,.055,-depth*ratio))
	var left:=minf(frame.origin.x,(frame*(Vector3.RIGHT*width)).x)
	kit.set_meta("footprint",Rect2(left,-depth*ratio,width*ratio,depth*ratio))
	if not kit.address.get("fromInside",false):
		var contents:Contents
		for i in plan.levels.size():
			var floor_frame:=frame.translated_local(Vector3.UP*(i*STOREY))
			var level:Dictionary=plan.levels[i]
			clear_glass=level.has("pieces")
			kit.pivot=floor_frame
			if clear_glass:
				inside(level)
				if level.pieces and level.windows.any(func(edge):return not edge.is_empty()):
					if not contents:
						contents=Contents.new()
						contents.name="WindowInterior"
						kit.add_child(contents)
					contents.stage(floor_frame,level.pieces)
			else:
				part(width*.5,STOREY*.5,depth*.5,width-.1,STOREY-.05,depth-.1,INK)
			for side in 4:
				var offset:Vector3=[Vector3(width,0,0),Vector3(width,0,depth),Vector3(0,0,depth),Vector3.ZERO][side]
				var turn:float=[PI,PI*.5,0.,-PI*.5][side]
				kit.pivot=floor_frame*Transform3D(Basis(Vector3.UP,turn),offset)
				var span:=width if side%2==0 else depth
				var reverse:=side<2
				# HTTP JSON indices arrive as floats. Array.has compares types,
				# so normalize before matching wall tile numbers.
				var entrances:=PackedInt32Array(doors[side]) if i==0 and doors else PackedInt32Array()
				if i==0 and side==2:entrances.append(floori(plan.width*.5))
				elevation(span,PackedInt32Array(level.windows[side]),reverse,side,entrances)
		kit.pivot=frame.translated_local(Vector3.UP*(height-3.54-.01))*Transform3D(Basis.from_scale(Vector3(1.,1.,depth/6.)),Vector3.BACK*depth)
		kit.roofline(true,width,roof,cover,trim)
		kit.set_meta("apertures",aperture_count)
		if glass:
			kit.add_child(glazing(glass))
	# Seeing out and looking back from the pavement use the very same porch.
	kit.pivot=Transform3D.IDENTITY
	part(6.,.043,.203,1.28,.085,.52,trim)
	part(6.,2.383,.277,1.48,.112,.77,cover)
	part(6.,2.319,.276,1.39,.037,.738,CREAM)
	for s in [-1,1]:
		part(6.+s*.478,2.19,.161,.044,.368,.051,trim,.0,-.84)
		part(6.+s*.51,1.926,.075,.115,.347,.15,INK)
		part(6.+s*.51,1.929,.106,.103,.268,.137,BULB)
	kit.pivot=Transform3D(Basis.IDENTITY,Vector3(DRIVE-4.5,0,0))
	kit.garage(wall,cover,Color("617a82"))
	kit.pivot=Transform3D.IDENTITY

func part(x:float,y:float,z:float,w:float,h:float,d:float,tint:Color,roll:=0.,pitch:=0.) -> void:
	kit.part("box",x,y,z,w,h,d,tint,roll,pitch)

func inside(level:Dictionary) -> void:
	part(width*.5,STOREY-.032,depth*.5,width,.06,depth,Color("eddfcb",.7))
	for strip in level.stripes:
		var style:String=strip[3]
		var color:String=Finishes.STYLES[style][2] if Finishes.STYLES.has(style) else BASE.get(style,"a47554")
		part((strip[0]+strip[2]*.5)*.5,-.014,strip[1]*.5+.25,strip[2]*.5,.029,.5,Color(color,.7))
	for cut in level.walls:
		var x:float=(cut[0]+cut[2]*.5)*.5
		var z:float=(cut[1]+cut[3]*.5)*.5
		part(x,STOREY*.5,z,cut[2]*.429+.071,STOREY,cut[3]*.429+.071,Color("d5c4ae",.7))
		part(x,.396,z,cut[2]*.417+.083,.791,cut[3]*.417+.083,Color("294f50",.7))
	for row in ceili(depth/4.):
		var z:=(row+.5)*depth/ceili(depth/4.)
		for col in ceili(width/4.):
			var x:=(col+.5)*width/ceili(width/4.)
			part(x,STOREY-.093,z,.44,.068,.44,INK)
			part(x,STOREY-.133,z,.4,.021,.4,BULB)

func doorway(x:float,key:Vector2i,clear:bool) -> void:
	# Capture the actual rendered frame before batching. Both street picking
	# and walk-out use it, including reversed tile order and a mirrored lot.
	var elevation_frame:Transform3D=kit.pivot
	var frame:=elevation_frame.translated_local(Vector3.RIGHT*x)
	# Keep the porch door at human scale. Adjacent doors and windows leave
	# only half a metre for each leaf, so fit the trim between those panels.
	var primary:=key==Vector2i(2,roundi(2.*entry-.5))
	if primary:frame.basis=frame.basis.orthonormalized()
	if not clear:frame.basis.x=elevation_frame.basis.x*.55
	kit.doors[key]=frame
	kit.pivot=frame
	part(0,1.056,.057,.862,2.112,.071,CREAM)
	part(0,1.025,.101,.758,2.05,.058,cover)
	part(0,1.49,.142,.576,.817,.032,INK)
	for i in 3:part(0,1.237+i*.254,.161,.51,.221,.016,Color("68898a"))
	part(0,.599,.139,.576,.72,.032,cover.darkened(.28))
	part(0,.599,.163,.517,.658,.022,cover)
	part(.288,1.057,.182,.046,.211,.065,BRASS)
	if not primary:part(0,.012,.146,.92,.05,.37,trim)
	kit.pivot=elevation_frame

func elevation(span:float,windows:PackedInt32Array,reverse:bool,side:int,doors:PackedInt32Array) -> void:
	# Long blank runs use a single wall. Merge adjacent panes into one
	# continuous opening with a mullion on each original tile boundary.
	var count:=roundi(span*2.)
	var start:=0
	while start<count:
		var tile:=count-1-start if reverse else start
		var is_entry:=doors.has(tile)
		var pane:=windows.has(tile)
		var end:=start+1
		while not is_entry and end<count:
			var next:=count-1-end if reverse else end
			if doors.has(next) or pane!=windows.has(next):break
			end+=1
		var x:=(start+end)*.25
		var w:=(end-start)*.5
		if is_entry:
			part(x,1.29,0,w,2.58,.083,trim)
			var clear:=tile>0 and tile<count-1 and not (doors.has(tile-1) or doors.has(tile+1) or windows.has(tile-1) or windows.has(tile+1))
			doorway(x,Vector2i(side,tile),clear)
		elif pane:
			window(x,w,end-start)
		else:
			part(x,STOREY*.5,0,w,STOREY,.088,wall)
			if w>1.:
				# Shallow shadow lines break up the long siding between openings.
				for i in 10:
					part(x,.382+i*.212,.047,w,.016,.012,wall.darkened(.16))
					part(x,.395+i*.212,.048,w,.01,.013,wall.lightened(.07))
			part(x,.396,-.047,w,.791,.017,Color("38615e",.7))
			part(x,.785,-.057,w,.04,.017,Color("714a35",.7))
		start=end
	part(span*.5,.109,.012,span,.219,.121,trim)
	part(span*.5,.23,.032,span,.038,.118,CREAM)
	part(span*.5,STOREY-.126,.009,span,.251,.103,wall)
	part(span*.5,STOREY-.018,.052,span,.092,.076,trim)
	for x in [.043,span-.043]:
		part(x,STOREY*.5,.04,.087,STOREY,.061,CREAM)
		part(x,.173,.068,.13,.346,.067,trim)

func window(x:float,w:float,panes:int) -> void:
	aperture_count+=panes
	part(x,.443,0,w,.887,.088,wall)
	part(x,2.387,0,w,.526,.088,wall)
	part(x,.865,.026,w+.089,.086,.204,trim)
	part(x,2.134,.034,w+.059,.087,.125,CREAM)
	part(x,2.185,.05,w+.101,.032,.155,trim)
	for i in panes+1:
		part(x-w*.5+.028+i*(w-.056)/panes,1.5,.014,.056,1.23,.109,CREAM)
	part(x,1.783,.019,w-.048,.048,.105,CREAM)
	if not clear_glass:
		part(x,1.5,.008,w,1.245,.031,Color("45606a"))
		for i in 11:
			part(x,1.019+i*.095,.022,w-.049,.051,.017,Color("88a4a1"),.0,.62)
		return
	if not glass:
		glass=SurfaceTool.new()
		glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	append_pane(glass,kit.pivot,x,w)

static func append_pane(mesh:SurfaceTool,frame:Transform3D,x:float,w:float) -> void:
	for sign_v in [Vector2(-1,1),Vector2(1,1),Vector2(1,-1),Vector2(-1,1),Vector2(1,-1),Vector2(-1,-1)]:
		mesh.set_normal(frame.basis.z.normalized())
		mesh.add_vertex(frame*Vector3(x+(w*.5-.022)*sign_v.x,1.5+.612*sign_v.y,.012))

static func glazing(mesh:SurfaceTool) -> MeshInstance3D:
	var windows:=MeshInstance3D.new()
	windows.name="Glazing"
	windows.mesh=mesh.commit()
	var coat:=ShaderMaterial.new()
	coat.shader=preload("res://scripts/home_glazing.gdshader")
	windows.material_override=coat
	windows.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	windows.visibility_range_end=Contents.RANGE
	return windows

static func sample_pane() -> MeshInstance3D:
	var pane:=SurfaceTool.new()
	pane.begin(Mesh.PRIMITIVE_TRIANGLES)
	append_pane(pane,Transform3D.IDENTITY,0.,1.)
	var draw:=glazing(pane)
	draw.position=Vector3(0.,-1.5,-1.)
	return draw
