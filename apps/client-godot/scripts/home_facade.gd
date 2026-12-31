extends RefCounted
## Committed home elevations, shared by the garden editor and the streamed lot.
## In these coordinates +Z faces the garden.
## The garage occupies its own strip of the lot. The block owns both the shell and the room.
const Door=preload("res://scripts/home_door.gd")
const Contents=preload("res://scripts/window_furniture.gd")
const Finishes=preload("res://scripts/finish_catalog.gd")
const Switches=preload("res://scripts/home_switches.gd")
const STOREY:float=Contents.STOREY
# Same model-space heights as the playable frames in tools/art/building.mjs.
const UNIT:float=STOREY/4.25
const SILL:float=1.512*UNIT
const LINTEL:float=3.68*UNIT
const MIDDLE:float=(LINTEL+SILL)*.5
const OPENING:float=LINTEL-SILL
# A 14 m square starts behind the six-metre public strip. Keep a 5.5 m
# garden, 8 m for the house and half a metre behind it. Leave at least .8 m
# between the largest wall and the garage for side doors and pedestrians.
const LOT:=14
const FRONT:=-1.5
# Reference the house centre rather than the off-centre door tile. Both
# mirrored 9 m plans then leave the full 4 m driveway along the lot edge.
const PORCH:=4.8
const ENTRY_SHIFT:=.25
const DRIVE:=7.2
const GARAGE_POST:=1.80
const PORCH_HEIGHT:=2.028
const GARAGE_WALL:=.18
const GARAGE_HALF:=GARAGE_POST+GARAGE_WALL*.5
const BAY_DEPTH:=3.5
const HALF_SPAN:=4.5
const FLOOR:=.055
const YARD_ORIGIN:=Vector2(.5,.5)
const GARAGE_LAMP:=Vector3(PORCH+YARD_ORIGIN.x+DRIVE,2.351,3.-BAY_DEPTH+.14)
const CREAM:=Color("fff3d7")
const INK:=Color("273843")
const BRASS:=Color("dda554")
const BULB:=Color(Color("ffdf99"),0.)
const BASE:={"oak-plank":"b57940","walnut-plank":"704530","terrazzo":"c8b6a7","white-hex":"e4e1dd",
	"slate-tile":"526672","commercial-vinyl":"5d504a","pattern-cement":"728487","sealed-concrete":"7c8482"}
const FLOOR_MOTIFS:={"oak-plank":1,"walnut-plank":2,"slate-tile":3,"plank":4,"chevron":5,"parquet":6,"checker":7}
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
var lining:Dictionary={}
# Opaque apartments and the empty levels between homes use a bounded set
# of repeated local profiles. Never retain a scene, interior or furnishing.
static var closed_profiles:Dictionary={}
const MAX_CLOSED_PROFILES:=48

static func custom(place:Dictionary) -> bool:
	return place.get("snapshot",{}).get("buildSite",place.get("buildSite",false))

# Each corner of a road-bounded block owns a 14 m square behind the
# pavement. Garden orientation, house size and the chosen doors don't
# move these survey lines. A corner deed excludes the diagonal neighbour.
static func on_deed(place:Dictionary,p:Vector2) -> bool:
	var inward:=1. if fposmod(place.x,40.)<20. else -1.
	var local:=(p-Vector2(place.x,place.z))*Vector2(inward,-float(place.facing))+Vector2(4.,4.)
	if not Rect2(0.,0.,28.,28.).has_point(local):return false
	var across:=local.x>=LOT
	var back:=local.y>=LOT
	match place.get("parcelShape","single"):
		"wide":return not back
		"deep":return not across
		"corner":return not (across and back)
		"block":return true
		_:return not (across or back)

static func plot_size(place:Dictionary) -> Vector2i:
	var snapshot:Dictionary=place.get("snapshot",{})
	return Vector2i(snapshot.get("width",place.get("planWidth",22)),snapshot.get("height",place.get("planHeight",18)))

static func front_z(place:Dictionary) -> float:
	if not custom(place):return FRONT
	var span:=plot_size(place)
	return maxf(FRONT,span.y*.5*parcel_scale(span.x,span.y,[],place)-9.5-expansion(place).y)

# Both the outside camera and the walkable room use this exact parcel frame.
static func to_street(place:Dictionary,span:Vector2i,level:int,doors:float,garden:Dictionary) -> Transform3D:
	var side:=float(place.facing)
	var fit:=parcel_scale(span.x,span.y,garden.get("objects",[]),place) if place.has("residential") or place.has("snapshot") else 1.
	var offset_z:=front_z(place) if place.has("residential") or place.has("snapshot") else 2.67 if garden else 3.38
	var anchor:=Vector3(place.x+doors,FLOOR+STOREY*(level+int(place.get("apartmentFloor",0))),place.z+offset_z*side)
	var local:=Vector3(floorf(span.x*.5)*.5+.25,0.,span.y*.5)
	var axes:=Basis.from_scale(Vector3(side*fit,1.,side*fit))
	return Transform3D(axes,anchor-axes*local)

static func frontage_direction(place:Dictionary) -> float:
	# World +X is street-right when the entrance faces +Z.
	if place.has("residential") or place.has("snapshot"):
		match place.get("exterior",{}).get("garageSide",""):
			"left":return -float(place.facing)
			"right":return float(place.facing)
	return 1. if fposmod(place.x,40.)<20. else -1.

# The garden grid starts at the garage-side square. A double frontage
# puts the garage on the outside edge and centres the house on the deed.
static func expansion(place:Dictionary) -> Vector2:
	if not custom(place) and place.get("exterior",{}).get("grounds","lawn")!="lawn":return Vector2.ZERO
	match place.get("parcelShape","single"):
		"wide":return Vector2(7,0)
		"deep","corner":return Vector2(0,14)
		"block":return Vector2(7,14)
	return Vector2.ZERO

static func entry_offset(place:Dictionary) -> float:
	var inward:=1. if fposmod(place.x,40.)<20. else -1.
	if custom(place):
		var span:=plot_size(place)
		if place.has("foundation"):
			return float(place.facing)*(floorf(span.x*.5)*.5+ENTRY_SHIFT-span.x*.25)
		return inward*(3.+expansion(place).x)+ENTRY_SHIFT*float(place.facing)*parcel_scale(span.x,span.y,[],place)
	return inward*(3.+expansion(place).x)+frontage_direction(place)*(PORCH-LOT*.5)+ENTRY_SHIFT*float(place.facing)

static func parcel_scale(tiles:int,rows:int,objects:Array=[],place:Dictionary={}) -> float:
	if place.get("cityLot") and custom(place):return 1.
	var extra:=expansion(place)
	# A free-standing garage no longer reserves a strip along the whole deed.
	if custom(place):return minf(1.,minf((14.+2.*extra.x)/(tiles*.5),(13.+extra.y)/(rows*.5)))
	var span:=floorf(tiles*.5)*.5+.25
	var deep:=rows*.5
	var fit:=minf(1.,minf((HALF_SPAN+extra.x+ENTRY_SHIFT)/span,(8.+extra.y)/deep))
	fit=minf(fit,(HALF_SPAN+extra.x-ENTRY_SHIFT)/(tiles*.5-span))
	# Keep legacy landscaping untouched, including the second frontage.
	for obj in objects:
		if obj.y>=-1 or (obj.x>=LOT and not extra.x) or obj.y< -9-extra.y:continue
		var tile_x:=float(LOT-1-obj.x if obj.x>=LOT else obj.x)
		var room:=absf(tile_x+.5-PORCH+extra.x)-1.15
		var side:=minf((room+ENTRY_SHIFT)/span,(room-ENTRY_SHIFT)/(tiles*.5-span))
		var rear:float=(-obj.y-1.-1.15)/deep
		fit=minf(fit,maxf(side,rear))
	return maxf(fit,.05)

static func plan_frame(address:Dictionary,span:Vector2i) -> Transform3D:
	var fit:=parcel_scale(span.x,span.y,address.exterior.get("objects",[]),address)
	var facing:=-1. if address.get("flipPlan",false) else 1.
	var entry_x:=PORCH+YARD_ORIGIN.x-expansion(address).x+facing*ENTRY_SHIFT
	if custom(address):entry_x=7.5-expansion(address).x+facing*ENTRY_SHIFT*fit
	var pivot:=floorf(span.x*.5)*.5+.25
	return Transform3D(Basis.from_scale(Vector3(facing*fit,1.,fit)),Vector3(entry_x-facing*pivot*fit,FLOOR,-span.y*.5*fit))

var contents:Contents
var plan:Dictionary
var frame:Transform3D
var front:Vector2i
var open_gate:=false
var doors:Array
var unit:int

func schedule(artist,snapshot:Dictionary,paint:Color,roof:String,tiles:Color,jobs:Array[Callable]) -> void:
	kit=artist
	plan=snapshot
	wall=paint
	# Keep pale siding below display white when it catches direct sun.
	if kit.address.get("cityLot",false) and paint.get_luminance()>.83:wall=paint.darkened(.115)
	trim=wall.darkened(.52)
	cover=tiles
	width=plan.width*.5
	depth=plan.height*.5
	unit=int(kit.address.get("apartmentFloor",0))
	var floors:=maxi(unit+plan.levels.size(),int(kit.address.get("apartmentStories",1)))
	height=STOREY*floors+.12
	entry=floorf(plan.width*.5)*.5+.25
	doors=plan.get("doors",[])
	front=Vector2i(2,floori(plan.width*.5))
	# A gap on a lower level opens its side, not the roof above a finished
	# top floor. Match the ceiling the resident sees on the last storey.
	var covered:bool=floors>plan.levels.size() or not plan.levels.back().get("gaps",[])
	for gap in plan.levels[0].get("gaps",[]):
		if gap[0]==front.x and front.y>=gap[1] and front.y<gap[1]+gap[2]:open_gate=true
	if kit.address.has("foundation"):open_gate=true
	frame=plan_frame(kit.address,Vector2i(plan.width,plan.height))
	var ratio:=frame.basis.x.length()
	var door_x:=(frame*(Vector3.RIGHT*entry)).x
	if not open_gate and not kit.address.has("apartmentStories") and kit.address.get("cityLot",false):
		kit.set_meta("porch_light",Vector3(door_x,PORCH_HEIGHT,.106))
	var left:=minf(frame.origin.x,(frame*(Vector3.RIGHT*width)).x)
	kit.set_meta("footprint",Rect2(left,-depth*ratio,width*ratio,depth*ratio))
	if not kit.address.get("fromInside",false):
		var flat_only:bool=kit.address.get("flatOnly",false)
		var occupied:Array=kit.address.get("sharedFloors",[])
		for i in (plan.levels.size() if flat_only else floors):
			# Playable wall meshes carry the chosen indoor finish on both
			# faces. Apply the matching street siding only outside the room.
			if i<plan.levels.size() and kit.address.get("cityLot",false) and kit.address.get("walkAllFloors",false) and not kit.address.get("tower",false) and not custom(kit.address):
				jobs.append(street_finish.bind(i))
			# A furnished city tour mounts each saved floor in this frame.
			# Keep the roof and neighbouring apartments in the street shell.
			if i>0 and i<plan.levels.size() and kit.address.get("walkAllFloors",false):continue
			# Build the saved unit first so it still owns the live room
			# and furniture layers. Fill the other storeys around it.
			var physical:int=i+unit if i<plan.levels.size() else i-plan.levels.size() if i<unit+plan.levels.size() else i
			if i>=plan.levels.size() and physical in occupied:continue
			jobs.append(storey.bind(i,physical,i==floors-1 and not covered))
	jobs.append(finish_shell.bind(roof,covered,door_x))

# Reuse the room's actual window spans and enlarged entry cut. These
# narrow strips join the same shell instance batch, including upstairs.
func street_finish(i:int) -> void:
	var floor_frame:=frame.translated_local(Vector3.UP*((i+unit)*STOREY))
	var level:Dictionary=plan.levels[i]
	for edge in 4:
		var span:=width if edge%2==0 else depth
		var count:=roundi(span*2.)
		var offset:Vector3=[Vector3(width,0,0),Vector3(width,0,depth),Vector3(0,0,depth),Vector3.ZERO][edge]
		var turn:float=[PI,PI*.5,0.,-PI*.5][edge]
		kit.pivot=floor_frame*Transform3D(Basis(Vector3.UP,turn),offset)
		var panes:=PackedInt32Array(level.windows[edge])
		var openings:=PackedInt32Array(doors[edge]) if i==0 and doors else PackedInt32Array()
		if edge==2 and i==0 and not openings.has(front.y):openings.append(front.y)
		var cuts:=Door.offsets(count,openings,frame.basis.x.length())
		var start:=0
		while start<count:
			var door:=openings.has(start)
			var pane:=panes.has(start)
			var end:=start+1
			while end<count and openings.has(end)==door and panes.has(end)==pane:end+=1
			var a:=start*.5+cuts[start]
			var b:=end*.5+cuts[end]
			var w:=b-a
			var x:float=(a+b)*.5
			if edge<2:x=span-x
			if pane or door:
				part(x,(STOREY+LINTEL)*.5,.079,w,STOREY-LINTEL,.067,wall)
				part(x,LINTEL-.039,.107,w+.095,.129,.084,trim)
				part(x,LINTEL+.013,.127,w+.129,.032,.087,CREAM)
				var bottom:=0. if door else SILL
				for signum in [-1.,1.]:
					part(x+signum*(w*.5-.025),(LINTEL+bottom)*.5,.082,.077,LINTEL-bottom,.114,trim)
				if pane:
					part(x,SILL*.5,.079,w,SILL,.067,wall)
					part(x,SILL,.114,w+.106,.104,.155,trim)
					part(x,SILL+.052,.123,w+.14,.025,.139,CREAM)
			else:
				part(x,STOREY*.5,.079,w,STOREY,.067,wall)
			if not door:
				# Furnished homes have a separate outer skin. Match the empty
				# shell's courses across narrow strips and below the sill.
				for row in 10:
					var course:=.382+row*.212
					if pane and course>SILL-.07:break
					part(x,course,.114,w,.022,.01,wall.darkened(.12))
				part(x,.109,.104,w,.219,.086,trim)
				part(x,.23,.115,w,.038,.083,CREAM)
			start=end
		part(span*.5,STOREY-.061,.12,span,.11,.056,trim)
		for x in [.043,span-.043]:
			part(x,STOREY*.5,.103,.107,STOREY,.098,CREAM)
			part(x,.173,.121,.13,.346,.067,trim)

func storey(i:int,physical:int,open_roof:bool) -> void:
	var floor_frame:=frame.translated_local(Vector3.UP*(physical*STOREY))
	var level:Dictionary=plan.levels[i] if i<plan.levels.size() else {"windows":[[1,2],[2,3],[1,2,int(plan.width)-3,int(plan.width)-2],[2,3]]}
	clear_glass=level.has("pieces")
	kit.pivot=floor_frame
	var profile:Array=[]
	var first_box:=0
	var aperture_start:=aperture_count
	if unit>0 and not clear_glass and kit.address.get("street",false) and not level.get("gaps",[]) and not level.get("shell",[]) and not level.get("lining",[]):
		# Include the full local frame so flipped properties, landing
		# heights and wide deeds never reuse a different door.
		profile=[width,depth,floor_frame,wall,cover,i==0,level.windows,doors if i==0 else []]
		if not kit.rows.has("box"):kit.rows.box=[]
		if closed_profiles.has(profile):
			var saved:Dictionary=closed_profiles[profile]
			kit.rows.box.append_array(saved.boxes)
			aperture_count+=saved.count
			if i==0:
				kit.doors.merge(saved.doors,true)
				kit.set_meta("hinge_offset",saved.hinge)
			return
		first_box=kit.rows.box.size()
	if clear_glass:
		var steps:=Rect2i()
		if level.get("steps"):steps=Rect2i(level.steps[0],level.steps[1],2,2)
		var above:bool=i+1<plan.levels.size()
		if i==0:
			var exterior:Dictionary=kit.rows
			kit.rows=lining
			inside(level,steps,false,above)
			kit.rows=exterior
		else:inside(level,steps,true,above)
		if (level.pieces or steps.has_area()) and (i==0 or level.get("gaps",[]) or level.windows.any(func(edge):return not edge.is_empty())):
			if not contents:
				contents=Contents.new()
				contents.name="WindowInterior"
				kit.add_child(contents)
			contents.stage(floor_frame,level.pieces,steps,i>0,i>0 and above)
	elif not level.get("gaps",[]):
		part(width*.5,STOREY*.5,depth*.5,width-.1,STOREY-.05,depth-.1,INK)
	elif i>0:
		# Preserve a private building's outline without revealing the
		# chosen finishes, stair position or interior fittings.
		part(width*.5,-.035,depth*.5,width,.1,depth,CREAM)
	# Never leave the simplified wall faces behind the playable brick,
	# plaster or tile. All ground-level geometry yields together.
	var shell_rows:Dictionary=kit.rows
	if i==0 and clear_glass:kit.rows=lining
	for side in 4:
		var offset:Vector3=[Vector3(width,0,0),Vector3(width,0,depth),Vector3(0,0,depth),Vector3.ZERO][side]
		var turn:float=[PI,PI*.5,0.,-PI*.5][side]
		kit.pivot=floor_frame*Transform3D(Basis(Vector3.UP,turn),offset)
		var span:=width if side%2==0 else depth
		var reverse:=side<2
		# HTTP JSON indices arrive as floats. Array.has compares types,
		# so normalize before matching wall tile numbers.
		var entrances:=PackedInt32Array(doors[side]) if i==0 and doors else PackedInt32Array()
		var gaps:={}
		for gap in level.get("gaps",[]):
			if int(gap[0])==side:
				for j in int(gap[2]):gaps[int(gap[1])+j]=true
		if i==0 and side==2 and not open_gate:entrances.append(front.y)
		elevation(span,PackedInt32Array(level.windows[side]),reverse,side,entrances,level.get("lining",[]),i==0,gaps)
	for panel in level.get("shell",[]):
		if clear_glass and panel[4]=="solid":continue # inside() uses the chosen wall finish
		var turn:float=-PI*.5 if panel[3] else 0.
		kit.pivot=floor_frame*Transform3D(Basis(Vector3.UP,turn),Vector3(panel[0]*.5,0.,panel[1]*.5))
		var length:=int(panel[2]+panel[3])
		match panel[4]:
			"window":window(length*.25,length*.5,length,0.,0.,"painted-plaster")
			"door":doorway(length*.25,length*.5)
			_:
				part(length*.25,STOREY*.5,0.,length*.5,STOREY,.088,wall)
				part(length*.25,.076,0.,length*.5,.152,.107,trim)
	kit.rows=shell_rows
	if profile:
		if closed_profiles.size()>=MAX_CLOSED_PROFILES:closed_profiles.erase(closed_profiles.keys().front())
		closed_profiles[profile.duplicate(true)]={"boxes":kit.rows.box.slice(first_box),"count":aperture_count-aperture_start,
			"doors":kit.doors.duplicate() if i==0 else {},"hinge":kit.get_meta("hinge_offset",0.)}
	if i==0 and plan.get("garage"):
		var bay:=preload("res://scripts/home_garage.gd").new(plan.garage,kit.address.get("mine",false))
		bay.transform=frame*bay.transform
		kit.add_child(bay)
	if open_roof:
		kit.pivot=floor_frame
		for rect in level.get("cover",[]):
			var cx:float=(rect[0]+rect[2]*.5)*.5
			var cz:float=(rect[1]+rect[3]*.5)*.5
			part(cx,STOREY+.086,cz,rect[2]*.5,.092,rect[3]*.5,cover)
			part(cx,STOREY+.02,cz,rect[2]*.5,.042,rect[3]*.5,trim)
	if i==0 and clear_glass and glass:
		var ground_panes:=glazing(glass)
		ground_panes.name="GroundGlass"
		kit.add_child(ground_panes)
		glass=null
	if i==0 and clear_glass and not open_gate:
		var door:=Door.new()
		if kit.address.get("cityLot",false):door.paint(kit.address.exterior)
		kit.add_child(door)
		door.transform=kit.doors[front].translated_local(Vector3.RIGHT*kit.get_meta("hinge_offset",0.))

func finish_shell(roof:String,covered:bool,door_x:float) -> void:
	if not kit.address.get("fromInside",false):
		var flat_only:bool=kit.address.get("flatOnly",false)
		kit.pivot=frame.translated_local(Vector3.UP*(height-3.54-.01))*Transform3D(Basis.from_scale(Vector3(1.,1.,depth/6.)),Vector3.BACK*depth)
		if covered and not flat_only:kit.roofline(true,width,roof,cover,trim)
		kit.set_meta("apertures",aperture_count)
		# Keep the roof, upstairs, street-facing trim and porch in the block.
		# Only the cheap ground-floor representation yields to the walkable one.
		if lining:
			var shell:=Node3D.new()
			shell.name="Shell"
			kit.add_child(shell)
			kit.bake(shell)
			var proxy:=Node3D.new()
			proxy.name="GroundProxy"
			kit.add_child(proxy)
			kit.rows=lining
			kit.bake(proxy)
		if glass:
			kit.add_child(glazing(glass))
	# Seeing out and looking back from the pavement use the very same porch.
	if not open_gate and not kit.address.has("apartmentStories"):
		kit.pivot=Transform3D(Basis.IDENTITY,Vector3.RIGHT*door_x)
		part(0,.043,.203,1.54,.085,.52,trim)
		part(0,2.482,.277,1.76,.112,.77,cover)
		part(0,2.418,.276,1.69,.037,.738,CREAM)
		for s in [-1,1]:
			part(s*.72,2.289,.161,.044,.368,.051,trim,.0,-.84)
			part(s*.76,2.025,.075,.115,.347,.15,INK)
			part(s*.76,PORCH_HEIGHT,.106,.103,.268,.137,BULB)
	elif open_gate:
		# Two survey pegs mark the approach to an unbuilt plot.
		kit.pivot=Transform3D(Basis.IDENTITY,Vector3.RIGHT*door_x)
		for side in [-1.,1.]:
			part(side*.75,.23,.04,.055,.46,.055,Color("ba7f49"))
			part(side*.75,.405,.04,.057,.065,.057,Color("ffc44e"))
	# The garage mesh is centred on (10.5, -3) in the common exterior kit.
	kit.pivot=Transform3D(Basis.IDENTITY,Vector3(PORCH+YARD_ORIGIN.x+DRIVE-10.5,0,3.-BAY_DEPTH))
	if not custom(kit.address) and kit.address.get("hasGarage",true):kit.garage(wall,cover,Color("617a82"))
	kit.pivot=Transform3D.IDENTITY

func part(x:float,y:float,z:float,w:float,h:float,d:float,tint:Color,roll:=0.,pitch:=0.) -> void:
	# Only wall panels get the siding grain. Preserve the authored colours
	# and material codes of trim, glass and the separate interior lining.
	if tint==wall and kit.address.get("cityLot",false) and not custom(kit.address):
		tint.a8=205
	kit.part("box",x,y,z,w,h,d,tint,roll,pitch)

func inside(level:Dictionary,steps:Rect2i,upper:bool,above:bool) -> void:
	# Cut the same metre-square stair opening out of the lower ceiling
	# and upper floor. The guard and spiral stream with the furnishings.
	var open_sides:bool=not level.get("gaps",[]).is_empty()
	if above or not open_sides:
		if not above or not steps.has_area():
			ceiling(0.,width,0.,depth)
		else:
			var left:=steps.position.x*.5
			var back:=steps.position.y*.5
			ceiling(0.,left,0.,depth)
			ceiling(left+1.,width,0.,depth)
			ceiling(left,left+1.,0.,back)
			ceiling(left,left+1.,back+1.,depth)
	var circuits:={}
	var switched:={}
	var size:=Vector2i(width*2.,depth*2.)
	var indoors:={}
	for rect in level.get("cover",[]):
		if not above:ceiling(rect[0]*.5,(rect[0]+rect[2])*.5,rect[1]*.5,(rect[1]+rect[3])*.5)
		for y in range(int(rect[1]),int(rect[1]+rect[3])):
			for x in range(int(rect[0]),int(rect[0]+rect[2])):indoors[Vector2i(x,y)]=true
	for strip in level.stripes:
		var style:String=strip[3]
		var first:=int(strip[0])
		var y:=int(strip[1])
		var end:=first+int(strip[2])
		for x in range(first,end):
			var tile:=Vector2i(x,y)
			if not open_sides or indoors.has(tile):circuits[tile]=style
		if upper and steps.position.y<=y and y<steps.end.y:
			flooring(first,mini(end,steps.position.x),y,style)
			flooring(maxi(first,steps.end.x),end,y,style)
		else:flooring(first,end,y,style)
	for cut in level.walls:
		var x:float=(cut[0]+cut[2]*.5)*.5
		var z:float=(cut[1]+cut[3]*.5)*.5
		var finish:String=cut[4] if cut.size()>4 else "painted-plaster"
		part(x,STOREY*.5,z,cut[2]*.429+.071,STOREY,cut[3]*.429+.071,interior_color(finish))
		if finish=="painted-plaster":
			part(x,.396,z,cut[2]*.417+.083,.791,cut[3]*.417+.083,Color("294f50",.7))
	for index in level.get("controls",[]):
		var tile:=Vector2i(int(index)%size.x,floori(float(index)/size.x))
		if circuits.has(tile):switched[circuits[tile]]=true
	if circuits.is_empty():return
	var lighting:=Switches.ceiling_layout(size,steps,circuits,switched)
	for tile:Vector2i in lighting.points:
		kit.part("tube",tile.x*.5+.25,STOREY-.02,tile.y*.5+.25,.33,.038,.33,BULB)

func ceiling(x0:float,x1:float,z0:float,z1:float) -> void:
	if x1>x0 and z1>z0:part((x0+x1)*.5,STOREY-.022,(z0+z1)*.5,x1-x0,.03,z1-z0,Color("eddfcb",.7))

func flooring(first:int,end:int,y:int,style:String) -> void:
	if end<=first:return
	var info:Array=Finishes.STYLES.get(style,[])
	var color:=Color(info[2] if info else BASE.get(style,"a47554"),.745)
	var motif:int=FLOOR_MOTIFS.get(info[1] if info else style,0)
	var center:=Vector3((first+end)*.25,-.014,y*.5+.25)
	var span:=(end-first)*.5
	var pose:Transform3D=kit.pivot*Transform3D(Basis.from_scale(Vector3(span,.029,.5)),center)
	# The box winding is reversed on mirrored lots. Restore the original
	# saved coordinates in the shader so stair cutouts never reset a board.
	var signed_span:=-span if pose.basis.determinant()<0. else span
	kit.enqueue("floor_strip",pose,color,Color(center.x,center.z,signed_span,motif))

static func interior_color(style:String) -> Color:
	return Color(Finishes.WALLS.get(style,Finishes.WALLS["painted-plaster"])[1],.7)

func doorway(x:float,w:float) -> void:
	# An accessible home has the same walk-through opening as the room.
	# Private homes retain closed doors as well as the privacy blinds.
	part(x,(STOREY+LINTEL)*.5,0,w,STOREY-LINTEL,.088,wall)
	part(x,LINTEL-.076*UNIT,.001,w,.16*UNIT,.099,trim)
	part(x,LINTEL-.154*UNIT,.002,w,.041*UNIT,.103,CREAM)
	part(x,.012,.014,w,.024,.171,trim)
	for s in [-1,1]:
		part(x+s*.442*w,LINTEL*.5,0,.116*w,LINTEL,.093,trim)
		part(x+s*.398*w,LINTEL*.5,0,.026*w,LINTEL,.097,CREAM)
		part(x+s*.436*w,.146*UNIT,0,.128*w,.292*UNIT,.104,trim)
	if clear_glass:return
	var enamel:=Door.enamel(kit.address.exterior) if kit.address.get("cityLot",false) else cover
	part(x,1.10,.002,w*.78,2.20,.061,enamel)
	part(x,1.49,.04,w*.576,.817,.032,INK)
	for i in 3:part(x,1.237+i*.254,.061,w*.51,.221,.016,Color("68898a"))
	part(x,.599,.039,w*.576,.72,.032,enamel.darkened(.28))
	part(x,.599,.063,w*.517,.658,.022,enamel)
	part(x+.288*w,1.057,.082,.046,.211,.065,BRASS)

func elevation(span:float,windows:PackedInt32Array,reverse:bool,side:int,doors:PackedInt32Array,finishes:Array,ground:bool,gaps:Dictionary={}) -> void:
	var count:=roundi(span*2.)
	var step:=-1 if reverse else 1
	var cuts:=Door.offsets(count,doors,kit.pivot.basis.x.length())
	var paint:={}
	for run in finishes:
		if int(run[0])!=side:continue
		for i in int(run[2]):paint[int(run[1])+i]=run[3]
	var start:=0
	while start<count:
		var tile:=count-1-start if reverse else start
		if gaps.has(tile):
			start+=1
			continue
		var is_entry:=doors.has(tile)
		var pane:=windows.has(tile)
		var finish:String=paint.get(tile,"painted-plaster")
		var end:=start+1
		while end<count:
			var next:=count-1-end if reverse else end
			if gaps.has(next) or doors.has(next)!=is_entry:break
			if not is_entry and (pane!=windows.has(next) or finish!=paint.get(next,"painted-plaster")):break
			end+=1
		var first:float=-step*cuts[tile+int(reverse)]
		var last:float=step*cuts[tile+(end-start)*step+int(reverse)]
		var x:=(start+end)*.25+(last-first)*.5
		var w:=(end-start)*.5+first+last
		if is_entry:
			for i in range(start,end):
				var door_frame:Transform3D=kit.pivot.translated_local(Vector3.RIGHT*(i+.5)*.5)
				if end-start>1:door_frame.basis.x*=.55
				else:
					door_frame.basis.x*=w/Door.FRAME
					if side==2 and i==floori(width):kit.set_meta("hinge_offset",(last-first)*.5*Door.FRAME/w)
				kit.doors[Vector2i(side,count-1-i if reverse else i)]=door_frame
			doorway(x,w)
		else:
			part(x,.109,.012,w,.219,.121,trim)
			part(x,.23,.032,w,.038,.118,CREAM)
			if pane:window(x,w,end-start,first,last,finish)
			else:
				part(x,STOREY*.5,0,w,STOREY,.088,wall)
			# Continue the same courses through the short pieces below
			# sills and along narrow piers. Stop at the glazing and jambs.
			for i in 10:
				var course:=.382+i*.212
				if pane and course>SILL-.07:break
				part(x,course,.047,w,.014,.012,wall.darkened(.16))
				part(x,course+.012,.048,w,.009,.013,wall.lightened(.07))
			if clear_glass:
				var outside:Dictionary=kit.rows
				if ground:kit.rows=lining
				var h:float=SILL if pane else STOREY
				part(x,h*.5,-.046,w,h,.008,interior_color(finish))
				if finish=="painted-plaster":
					part(x,.396,-.054,w,.791,.017,Color("38615e",.7))
					part(x,.845,-.058,w,.081,.025,Color("714a35",.7))
				kit.rows=outside
		start=end
	if gaps:return
	part(span*.5,STOREY-.126,.05,span,.251,.015,wall)
	part(span*.5,STOREY-.018,.052,span,.092,.076,trim)
	for x in [.043,span-.043]:
		part(x,STOREY*.5,.04,.087,STOREY,.061,CREAM)
		part(x,.173,.068,.13,.346,.067,trim)

func window(x:float,w:float,panes:int,first:float,last:float,finish:String) -> void:
	aperture_count+=panes
	part(x,SILL*.5,0,w,SILL,.088,wall)
	part(x,(STOREY+LINTEL)*.5,0,w,STOREY-LINTEL,.088,wall)
	part(x,SILL,.026,w+.035,.165*UNIT,.204,trim)
	part(x,SILL+.077*UNIT,.026,w+.029,.045*UNIT,.206,CREAM)
	part(x,LINTEL-.067*UNIT,.014,w+.026,.142*UNIT,.126,trim)
	part(x,LINTEL-.14*UNIT,.014,w+.021,.03*UNIT,.128,CREAM)
	part(x,3.088*UNIT,.009,w,.078*UNIT,.085,CREAM)
	var transom:=finish in ["glass-partition","stainless-kitchen"]
	if transom:part(x,3.353*UNIT,0,w,.455*UNIT,.054,Color("8fabb2"))
	else:part(x,2.282*UNIT,.009,w,.056*UNIT,.084,CREAM)
	var left:=x-w*.5
	for i in panes:
		var wide:=.5+(first if i==0 else 0.)+(last if i==panes-1 else 0.)
		for side in [.048,.952]:part(left+wide*side,MIDDLE,0,.096*wide,OPENING,.093,trim)
		if not transom:part(left+wide*.5,MIDDLE,0,.051*wide,OPENING,.048,CREAM)
		left+=wide
	if not clear_glass:
		part(x,MIDDLE,-.044,w,OPENING,.028,Color("45606a"))
		for i in 11:
			part(x,SILL+.106+i*.109,-.019,w-.01,.051,.017,Color("88a4a1"),.0,.62)
		return
	if not glass:
		glass=SurfaceTool.new()
		glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	append_pane(glass,kit.pivot,x,w)

static func append_pane(mesh:SurfaceTool,frame:Transform3D,x:float,w:float) -> void:
	for sign_v in [Vector2(-1,1),Vector2(1,1),Vector2(1,-1),Vector2(-1,1),Vector2(1,-1),Vector2(-1,-1)]:
		mesh.set_normal(frame.basis.z.normalized())
		mesh.add_vertex(frame*Vector3(x+(w*.5-.01)*sign_v.x,MIDDLE+OPENING*.5*sign_v.y,.012))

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
	draw.position=Vector3(0.,-MIDDLE,-1.)
	return draw
